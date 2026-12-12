# RUST-TEMPLATE-FERRITE SYSTEM UPDATE SCRIPT
# Using pure ASCII to avoid encoding issues
#
# Works like update.ps1 in rust-template: run UpdateFerrite.bat, it downloads the fresh template
# from GitHub and overwrites the system files. The plugins folder is never touched.

$Repository = 'https://github.com/RobinPlay-2025/rust-template-ferrite.git'

function Write-Header($text) {
    Write-Host "`n>>> $text <<<`n" -ForegroundColor Yellow
}

Write-Header "STARTING SYSTEM UPDATE (Ferrite, Carbon)"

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
$SystemPaths = @(
    "bin",
    "carbon/managed",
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

$templateLibraries = git ls-tree -r --name-only FETCH_HEAD -- bin carbon/managed
$removedCount = 0
foreach ($file in (git ls-files -- bin carbon/managed)) {
    if ($templateLibraries -notcontains $file) {
        git rm --quiet --force -- $file 2>$null
        $removedCount++
        Write-Host "Removed: $file" -ForegroundColor DarkGray
    }
}
Write-Host "Outdated libraries removed: $removedCount"

Write-Header "DONE! UPDATE COMPLETE (100%)"
Write-Host "Total $totalFiles files processed. Your plugins folder is safe." -ForegroundColor Green

$versionFile = Join-Path $PSScriptRoot "ferrite-version.json"
if (Test-Path $versionFile) {
    try {
        $version = Get-Content $versionFile -Raw | ConvertFrom-Json
        Write-Host "Rust build $($version.steam.buildId), Carbon $($version.carbon.version)." -ForegroundColor Green
    } catch {
        Write-Warning "Could not read ferrite-version.json: $_"
    }
}
