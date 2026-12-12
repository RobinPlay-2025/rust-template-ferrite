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

# 1. Fetching updates from GitHub
Write-Host "--- Step 1: Downloading objects from GitHub ---" -ForegroundColor Cyan

# CHANGE: Безопасная очистка зависших lock-файлов без убийства сторонних процессов git
$indexLock = Join-Path $PSScriptRoot ".git/index.lock"
if (Test-Path $indexLock) {
    try {
        Remove-Item -Path $indexLock -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Warning "Could not remove .git/index.lock: $_"
    }
}

# CHANGE: пайпим ответ "n" в stdin и отключаем авто-repack + опциональные блокировки
# gc.auto=0 — предотвращает блокировку .idx при фоновом repack
# CHANGE: загрузка идёт с адреса шаблона, а не из origin: работает и в клоне, и в репозитории, созданном через Use this template
$nAnswers = ("n`n" * 10)
$nAnswers | git -c core.askPass= -c gc.auto=0 --no-optional-locks fetch --progress $Repository main

if ($LASTEXITCODE -ne 0) {
    Write-Host "!!! ERROR: Could not connect to GitHub !!!" -ForegroundColor Red
    exit 1
}

# 2. System paths list
# CHANGE: аналог списка оригинала: библиотеки (Managed), .github, файлы проекта и сам обновлятор.
# CHANGE: папка plugins и правила для ИИ-агентов в список не входят.
$SystemPaths = @(
    "bin",
    "carbon/managed",
    "ferrite-version.json",
    ".github",
    ".gitattributes",
    ".gitignore",
    "tools",
    "rust-template.sln",
    "rust.template.csproj",
    "FerriteCarbon.targets",
    "global.json",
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
# CHANGE: библиотеки, которых больше нет в шаблоне, удаляются: в этом шаблоне они подключаются по маске,
# CHANGE: и старый файл продолжал бы попадать в сборку. Папка plugins здесь не затрагивается.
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
