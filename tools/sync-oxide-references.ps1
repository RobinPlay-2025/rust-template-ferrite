<#
    Copies the Oxide for Ferrite assemblies needed to compile plugins from a server installation
    into the repository: oxide/.oxide/*.dll. Writes the "oxide" section of ferrite-version.json.
    Plugins, configs, data and logs of the server are never copied.
#>
param(
    [Parameter(Mandatory = $true)][string]$ServerPath,
    [string]$Destination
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

# Rewrite the "oxide" section of ferrite-version.json in place, keeping the rest of the file.
$versionFile = Join-Path $Destination $FerriteVersionFileName
$json = Get-Content -LiteralPath $versionFile -Raw | ConvertFrom-Json
$oxideSection = [pscustomobject]@{
    url     = 'https://downloads.oxidemod.com/artifacts/Oxide.Rust/ferrite/Oxide.Rust.zip'
    version = $version
}
$properties = @($json.PSObject.Properties | Where-Object { $_.Name -ne 'oxide' })
$properties += [pscustomobject]@{ Name = 'oxide'; Value = $oxideSection }
$out = [pscustomobject]@{}
foreach ($property in $properties) {
    $out | Add-Member -MemberType NoteProperty -Name $property.Name -Value $property.Value
}
# The JSON is written by hand so that Windows PowerShell 5.1 and PowerShell 7 produce identical files.
$text = $out | ConvertTo-Json -Depth 6
[IO.File]::WriteAllText($versionFile, (($text -replace "`r`n", "`n") + "`n"), (New-Object Text.UTF8Encoding $false))
Write-Host "Oxide $version synced. Version file: $versionFile"
