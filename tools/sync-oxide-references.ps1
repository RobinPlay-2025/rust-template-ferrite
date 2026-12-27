<#
    Copies the Oxide for Ferrite assemblies needed to compile plugins from a server installation
    into the repository: oxide/.oxide/*.dll. Writes the "oxide" section of ferrite-version.json.
    Plugins, configs, data and logs of the server are never copied.
#>
param(
    [Parameter(Mandatory = $true)][string]$ServerPath,
    [string]$Destination,
    # Latest builds reported by check-ferrite-updates.ps1; supplies the fresh Oxide etag.
    [string]$LatestJson
)

. (Join-Path $PSScriptRoot 'ferrite-common.ps1')
$ErrorActionPreference = 'Stop'

$ServerPath = (Get-Item -LiteralPath $ServerPath).FullName.TrimEnd('\')
if (-not $Destination) {
    $Destination = $FerriteRepositoryRoot
}
$Destination = (Get-Item -LiteralPath $Destination).FullName.TrimEnd('\')

if (-not (Test-Path -LiteralPath (Join-Path $ServerPath 'oxide/.oxide/Oxide.Core.dll') -PathType Leaf)) {
    throw "Oxide is missing on the server: oxide/.oxide/Oxide.Core.dll. Install it with install-oxide-ferrite.ps1."
}

$managed = Join-Path $Destination 'oxide/.oxide'
New-Item -ItemType Directory -Force -Path $managed | Out-Null
Sync-ManagedAssemblies -SourcePath (Join-Path $ServerPath 'oxide/.oxide') -TargetPath $managed

$version = Get-OxideFerriteVersion -ServerPath $ServerPath

# Rewrite the "oxide" section of ferrite-version.json through the shared writer, keeping the rest
# of the file's sections intact. The etag comes from the fresh check (LatestJson) when available,
# otherwise it is preserved from the existing file.
$versionFile = Join-Path $Destination $FerriteVersionFileName
$json = Get-Content -LiteralPath $versionFile -Raw | ConvertFrom-Json
$latest = $null
if ($LatestJson) {
    $latest = $LatestJson | ConvertFrom-Json
}
$etag = $null
$lastModified = $null
if ($latest -and $latest.oxide) {
    $etag = $latest.oxide.etag
    $lastModified = $latest.oxide.lastModified
}
elseif ($json.oxide) {
    $etag = $json.oxide.etag
    $lastModified = $json.oxide.lastModified
}
if (-not $etag) {
    throw "No Oxide etag available: run check-ferrite-updates.ps1 first or add an etag to $versionFile."
}
$oxideSection = [pscustomobject]@{
    url          = $FerriteOxideUrl
    etag         = $etag
    lastModified = $lastModified
    version      = $version
}
Write-FerriteVersionFile -Path $versionFile -Steam $json.steam -Carbon $json.carbon -Oxide $oxideSection
Write-Host "Oxide $version synced. Version file: $versionFile"
