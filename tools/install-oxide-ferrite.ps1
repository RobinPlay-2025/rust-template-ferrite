<#
    Installs Oxide for Ferrite (branch "ferrite" from downloads.oxidemod.com) into the Destination
    folder with an already installed Rust new-engine server. The layout matches a running server
    (oxide/.oxide/, patched bin/), so the folder can be used through RustServerPath or copied into
    the repository by sync-oxide-references.ps1.
#>
param(
    [Parameter(Mandatory = $true)][string]$Destination
)

. (Join-Path $PSScriptRoot 'ferrite-common.ps1')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Initialize-FerriteTls

# Oxide Ferrite artifact: built for the Steam new-engine branch, matching the plain "ferrite"
# build listed on https://oxidemod.com/downloads.
$OxideFerriteUrl = 'https://downloads.oxidemod.com/artifacts/Oxide.Rust/ferrite/Oxide.Rust.zip'

$Destination = (Get-Item -LiteralPath $Destination).FullName.TrimEnd('\')
if (-not (Test-Path -LiteralPath (Join-Path $Destination 'bin/ferrite-server.runtimeconfig.json'))) {
    throw "Destination is not a Ferrite server installation: bin/ferrite-server.runtimeconfig.json is missing. Install the server first with install-ferrite.ps1."
}

Write-Host "Installing Oxide Ferrite into $Destination"
$work = New-FerriteWorkDir
try {
    $zip = Join-Path $work 'Oxide.Rust.zip'
    Invoke-Download -Url $OxideFerriteUrl -Path $zip
    Expand-ZipTo -ZipPath $zip -Destination $Destination
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
if (-not (Test-Path -LiteralPath (Join-Path $Destination 'oxide/.oxide/Oxide.Core.dll'))) {
    throw "Oxide is missing after extracting Oxide.Rust.zip."
}

Write-Host "Installed Oxide Ferrite $(Get-OxideFerriteVersion -ServerPath $Destination)."
