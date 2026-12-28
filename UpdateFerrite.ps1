# RUST-TEMPLATE-FERRITE SYSTEM UPDATE SCRIPT
# Using pure ASCII to avoid encoding issues
#
# Works like update.ps1 in rust-template: run UpdateFerrite.bat, it downloads the fresh template
# from GitHub and overwrites the system files. The plugins folder is never touched.
# CHANGE: like the original updater, the framework (Oxide, Carbon or Both for multi-framework
# plugin development) can be picked interactively or passed as -Framework; the choice is synced
# to .vscode/settings.json and FerriteFramework.props.

param (
    [Parameter(Mandatory=$false)]
    [ValidateSet("Oxide", "Carbon", "Both", "Ask")]
    [string]$Framework = "Ask"
)

if ($Framework -eq "Ask") {
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "   SELECT FRAMEWORK TO UPDATE" -ForegroundColor Cyan
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "1. Oxide" -ForegroundColor White
    Write-Host "2. Carbon (Default)" -ForegroundColor White
    Write-Host "3. Oxide + Carbon (both frameworks for plugin development)" -ForegroundColor White
    Write-Host ""
    $choice = Read-Host "Choose option [1-3]"
    if ($choice -eq "1") { $Framework = "Oxide" }
    elseif ($choice -eq "3") { $Framework = "Both" }
    else { $Framework = "Carbon" }
}

# --- Automatic VS Code Setting Update ---
# CHANGE: runs for both interactive and explicit (-Framework Oxide|Carbon|Both) invocation.
$SettingsPath = Join-Path $PSScriptRoot ".vscode/settings.json"
if (Test-Path $SettingsPath) {
    try {
        $json = Get-Content $SettingsPath -Raw | ConvertFrom-Json
        $json.'dotnet.defaultSolutionConfiguration' = "Ferrite$Framework|Any CPU"
        $json | ConvertTo-Json -Depth 100 | Set-Content $SettingsPath
        Write-Host "--- VS Code configuration set to: Ferrite$Framework|Any CPU ---" -ForegroundColor Green
    } catch {
        Write-Warning "Could not update .vscode/settings.json: $_"
    }
}

$Repository = 'https://github.com/RobinPlay-2025/rust-template-ferrite.git'

function Write-Header($text) {
    Write-Host "`n>>> $text <<<`n" -ForegroundColor Yellow
}

Write-Header "STARTING SYSTEM UPDATE (Framework: $Framework)"

if (-not (Test-Path -LiteralPath (Join-Path $PSScriptRoot '.git'))) {
    Write-Host "!!! ERROR: This folder is not a clone of the template !!!" -ForegroundColor Red
    Write-Host "Clone it first: git clone $Repository" -ForegroundColor Red
    exit 1
}

# CHANGE: run git in the folder of the template, even if the bat was started from another folder
if ($PSScriptRoot) {
    Set-Location -LiteralPath $PSScriptRoot
}

# 1. Fetching updates from GitHub
Write-Host "--- Step 1: Downloading objects from GitHub ---" -ForegroundColor Cyan

# CHANGE: remove a stuck lock file instead of killing other git processes
$indexLock = Join-Path $PSScriptRoot ".git/index.lock"
if (Test-Path $indexLock) {
    try {
        Remove-Item -Path $indexLock -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Warning "Could not remove .git/index.lock: $_"
    }
}

# CHANGE: answer "n" to any prompt, disable auto-repack and optional locks
# gc.auto=0 prevents .idx locks during a background repack
# CHANGE: download from the template address instead of origin: works in a clone and in a repository
# CHANGE: created through "Use this template"
$nAnswers = ("n`n" * 10)
$nAnswers | git -c core.askPass= -c gc.auto=0 --no-optional-locks fetch --progress $Repository main

if ($LASTEXITCODE -ne 0) {
    Write-Host "!!! ERROR: Could not connect to GitHub !!!" -ForegroundColor Red
    exit 1
}

# 2. System paths list
# CHANGE: same idea as the original list: libraries (Managed), .github, AI rules (.knowlenge and
# CHANGE: .rust-analyzer there), project files and the updater itself.
# CHANGE: the plugins folder, editor settings (.vscode), README and LICENSE are not in the list,
# CHANGE: so they are never overwritten.
# CHANGE: oxide/.oxide, FerriteOxide.targets and FerriteFramework.props serve the Oxide configuration.
$SystemPaths = @(
    "bin",
    "carbon/managed",
    "oxide/.oxide",
    "ferrite-version.json",
    ".github",
    ".gitattributes",
    ".gitignore",
    ".cursor",
    ".cursorrules",
    ".windsurfrules",
    "AGENTS.md",
    "CLAUDE.md",
    "QWEN.md",
    "tools",
    "rust-template.sln",
    "rust.template.csproj",
    "FerriteCarbon.targets",
    "FerriteOxide.targets",
    "FerriteFramework.props",
    "global.json",
    "UpdateFerrite.bat",
    "UpdateFerrite.ps1"
)

Write-Host "--- Step 2: Overwriting system files (With Progress %) ---" -ForegroundColor Magenta

# Gather all files first to calculate total count
$allFiles = @()
foreach ($item in $SystemPaths) {
    $found = git ls-tree -r --name-only FETCH_HEAD $item
    if ($null -eq $found) {
        $allFiles += $item
    } else {
        $allFiles += $found
    }
}

$totalFiles = $allFiles.Count
$current = 0

foreach ($file in $allFiles) {
    if (-not [string]::IsNullOrWhiteSpace($file)) {
        $current++
        $percent = [Math]::Floor(($current / $totalFiles) * 100)

        # Display progress: [XX%] Overwriting: path ...
        Write-Host "[$percent%] Overwriting: $file ..." -ForegroundColor Gray

        git checkout FETCH_HEAD -- $file 2>$null
    }
}

# 3. Removing outdated libraries
# CHANGE: libraries that are no longer in the template are deleted: this template references them by
# CHANGE: a wildcard, so an old file would keep being compiled. The plugins folder is not touched here.
Write-Host "--- Step 3: Removing outdated libraries ---" -ForegroundColor Magenta

$templateLibraries = git ls-tree -r --name-only FETCH_HEAD -- bin carbon/managed oxide/.oxide
$removedCount = 0
foreach ($file in (git ls-files -- bin carbon/managed oxide/.oxide)) {
    if ($templateLibraries -notcontains $file) {
        git rm --quiet --force -- $file 2>$null
        $removedCount++
        Write-Host "Removed: $file" -ForegroundColor DarkGray
    }
}
Write-Host "Outdated libraries removed: $removedCount"

# CHANGE: Sync the default configuration with the picked framework.
# CHANGE: Step 2 overwrites csproj/props from the repository, so this runs strictly after it.
# CHANGE: Without this IDE compilation and `dotnet build` without -p:Configuration used the
# CHANGE: hardcoded default and gave false CS0246/CS0103 errors for plugins of the other framework.
# CHANGE: "Both" is not a FerriteFramework value - it only picks the solution configuration
# (FerriteBoth) in .vscode/settings.json above; the props fallback stays Oxide or Carbon, so the
# explicit build mapping for plugins that rely on Debug/Release keeps working with one framework.
if ($Framework -ne "Both") {
    $CsprojPath = Join-Path $PSScriptRoot "rust.template.csproj"
    if (Test-Path $CsprojPath) {
        try {
            $csprojContent = Get-Content $CsprojPath -Raw
            $csprojContent = $csprojContent -replace "<FerriteFramework>(Oxide|Carbon)</FerriteFramework>", "<FerriteFramework>$Framework</FerriteFramework>"
            Set-Content $CsprojPath $csprojContent -NoNewline
            Write-Host "--- Default framework set to: $Framework ---" -ForegroundColor Green
        } catch {
            Write-Warning "Could not update rust.template.csproj: $_"
        }
    }

    $FrameworkPropsPath = Join-Path $PSScriptRoot "FerriteFramework.props"
    if (Test-Path $FrameworkPropsPath) {
        try {
            $propsContent = Get-Content $FrameworkPropsPath -Raw
            $propsContent = $propsContent -replace "<FerriteFramework>(Oxide|Carbon)</FerriteFramework>", "<FerriteFramework>$Framework</FerriteFramework>"
            Set-Content $FrameworkPropsPath $propsContent -NoNewline
            Write-Host "--- FerriteFramework.props set to: $Framework ---" -ForegroundColor Green
        } catch {
            Write-Warning "Could not update FerriteFramework.props: $_"
        }
    }
} else {
    Write-Host "--- FerriteBoth selected: build with 'dotnet build -c FerriteBoth' or the VS Code configuration FerriteBoth|Any CPU ---" -ForegroundColor Green
}

Write-Header "DONE! UPDATE COMPLETE (100%)"
Write-Host "Total $totalFiles files processed. Your plugins folder is safe." -ForegroundColor Green

$versionFile = Join-Path $PSScriptRoot "ferrite-version.json"
if (Test-Path $versionFile) {
    try {
        $version = Get-Content $versionFile -Raw | ConvertFrom-Json
        Write-Host "Rust build $($version.steam.buildId), Carbon $($version.carbon.version)." -ForegroundColor Green
        if ($version.oxide) {
            Write-Host "Oxide $($version.oxide.version)." -ForegroundColor Green
        }
    } catch {
        Write-Warning "Could not read ferrite-version.json: $_"
    }
}
