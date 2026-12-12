<#
    Installs the Rust server (branch new-engine) through SteamCMD and the Carbon build for Ferrite
    into the Destination folder. The layout matches a running server, so the folder can be used
    through RustServerPath or copied into the repository by sync-ferrite-references.ps1.
#>
param(
    [Parameter(Mandatory = $true)][string]$Destination,
    [Parameter(Mandatory = $true)][string]$SteamCmdPath,
    # Latest builds reported by check-ferrite-updates.ps1; resolved again when omitted.
    [string]$LatestJson,
    [string]$GitHubToken
)

. (Join-Path $PSScriptRoot 'ferrite-common.ps1')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Initialize-FerriteTls

$steamCmd = Install-SteamCmd -Path $SteamCmdPath
if (-not $LatestJson) {
    $LatestJson = Get-FerriteLatest -SteamCmdPath $steamCmd -GitHubToken $GitHubToken | ConvertTo-Json -Depth 4 -Compress
}
$latest = $LatestJson | ConvertFrom-Json

New-Item -ItemType Directory -Force -Path $Destination | Out-Null
$Destination = (Get-Item -LiteralPath $Destination).FullName

Write-Host "Installing Rust $($latest.steam.branch) $($latest.steam.buildId) into $Destination"
$log = Join-Path $Destination 'steamcmd.log'
$arguments = @("+force_install_dir", $Destination, '+login', 'anonymous', '+app_update', "$FerriteSteamAppId", '-beta', $FerriteSteamBranch, '+quit')
$null = Invoke-SteamCmd -SteamCmdPath $steamCmd -Arguments $arguments -LogPath $log -Timeout (New-TimeSpan -Minutes 120)

$installed = Get-SteamManifestBuildId -ManifestPath (Join-Path $Destination "steamapps/appmanifest_$($FerriteSteamAppId).acf")
if (-not $installed) {
    throw "SteamCMD did not install app $FerriteSteamAppId. Log: $log"
}
if ($installed -ne $latest.steam.buildId) {
    Write-Warning "Steam delivered build $installed, expected $($latest.steam.buildId)."
}

$carbonUrl = "https://github.com/$FerriteCarbonRepository/releases/download/$([Uri]::EscapeDataString($latest.carbon.tag))/$($latest.carbon.asset)"
Write-Host "Installing Carbon $($latest.carbon.asset) from $($latest.carbon.tag)"
$work = New-FerriteWorkDir
try {
    $zip = Join-Path $work $latest.carbon.asset
    Invoke-Download -Url $carbonUrl -Path $zip -Sha256 $latest.carbon.sha256
    Expand-ZipTo -ZipPath $zip -Destination $Destination
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
if (-not (Test-Path -LiteralPath (Join-Path $Destination 'carbon/managed/Carbon.dll'))) {
    throw "Carbon is missing after extracting $($latest.carbon.asset)."
}

Write-Host "Installed Rust build $installed and $($latest.carbon.asset)."
