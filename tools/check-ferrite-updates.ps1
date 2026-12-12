<#
    Checks whether Rust (branch new-engine) or Carbon for Ferrite have new builds.
    Prints the result and appends it to GITHUB_OUTPUT when the variable is set.
#>
param(
    [Parameter(Mandatory = $true)][string]$SteamCmdPath,
    [string]$GitHubToken,
    [string]$VersionFile,
    # Report an update even when the builds have not changed.
    [switch]$Force
)

. (Join-Path $PSScriptRoot 'ferrite-common.ps1')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Initialize-FerriteTls

if (-not $VersionFile) {
    $VersionFile = Join-Path $FerriteRepositoryRoot $FerriteVersionFileName
}

$latest = Get-FerriteLatest -SteamCmdPath (Install-SteamCmd -Path $SteamCmdPath) -GitHubToken $GitHubToken

$current = $null
if (Test-Path -LiteralPath $VersionFile) {
    $current = Get-Content -LiteralPath $VersionFile -Raw | ConvertFrom-Json
}

$changed = $Force
if (-not $changed) {
    $changed = -not $current -or
        $current.steam.buildId -ne $latest.steam.buildId -or
        $current.carbon.tag -ne $latest.carbon.tag -or
        $current.carbon.asset -ne $latest.carbon.asset -or
        $current.carbon.sha256 -ne $latest.carbon.sha256
}

$snapshot = 'missing'
if ($current) {
    $snapshot = "Rust $($current.steam.buildId), Carbon $($current.carbon.asset)"
}

$lines = @(
    "changed=$($changed.ToString().ToLowerInvariant())",
    "latest=$($latest | ConvertTo-Json -Depth 4 -Compress)"
)
if ($env:GITHUB_OUTPUT) {
    [IO.File]::AppendAllText($env:GITHUB_OUTPUT, (($lines -join "`n") + "`n"))
}

Write-Host "Latest:   Rust $($latest.steam.branch) $($latest.steam.buildId), Carbon $($latest.carbon.tag) $($latest.carbon.asset)"
Write-Host "Snapshot: $snapshot"
Write-Host "Changed:  $changed"
