<#
    Points the project at an installed Ferrite server with Carbon. The path is stored in
    RustServer.local.props, which is ignored by git. With -Sync the reference assemblies of
    that server are also copied into the repository snapshot.
#>
param(
    [Parameter(Mandatory = $true)][string]$RustServerPath,
    [switch]$Sync
)

$ErrorActionPreference = 'Stop'
$server = (Get-Item -LiteralPath $RustServerPath).FullName.TrimEnd('\')
if (-not (Test-Path -LiteralPath $server -PathType Container)) {
    throw "RustServerPath must be a directory: $RustServerPath"
}

$requiredFiles = @(
    'bin/ferrite-server.runtimeconfig.json',
    'bin/Assembly-CSharp.dll',
    'carbon/managed/Carbon.dll'
)
foreach ($file in $requiredFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $server $file) -PathType Leaf)) {
        throw "Ferrite Carbon server file is missing: $file"
    }
}

$propsPath = Join-Path $PSScriptRoot 'RustServer.local.props'
$props = @"
<Project>
  <PropertyGroup Condition="'`$(RustServerPath)' == ''">
    <RustServerPath>$([Security.SecurityElement]::Escape($server))</RustServerPath>
  </PropertyGroup>
</Project>
"@
[IO.File]::WriteAllText($propsPath, (($props -replace "`r`n", "`n") + "`n"), (New-Object Text.UTF8Encoding $false))

if ($Sync) {
    & (Join-Path $PSScriptRoot 'tools/sync-ferrite-references.ps1') -ServerPath $server
}

Write-Host "RustServerPath: $server"
Write-Host 'References are read from this installation on every build.'
Write-Host 'Delete RustServer.local.props to use the repository snapshot again.'
