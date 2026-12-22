# 🧩 Шаблон плагина Rust для Carbon и Oxide на движке Ferrite

> ⚠️ Для работы нужны [Git](https://gitforwindows.org) 🔧 и .NET SDK 11. Версия SDK закреплена в `global.json`.

Готовый шаблон для разработки плагинов Rust на новом движке игры под Carbon или Oxide.
Все нужные библиотеки уже лежат в репозитории: игровые 🎮 — в `bin/`, библиотеки Carbon — в `carbon/managed/`,
библиотеки Oxide — в `oxide/.oxide/`. Компилировать плагины можно без установленного сервера.

⚠️ Для проверки плагина нужен реальный сервер: компиляция в редакторе не запускает хуки и не
проверяет логику. Поставить сервер можно скриптами из `tools/`:

```bash
# Сервер Rust (new-engine) + Carbon:
tools/install-ferrite.ps1 -Destination <путь> -SteamCmdPath <путь к SteamCMD>
# Плюс Oxide поверх уже установленного сервера:
tools/install-oxide-ferrite.ps1 -Destination <путь>
```

💡 Проще всего поставить и держать сервер через [RSM (Rust Server Manager)](https://boosty.to/robin-play.ru)
с Boosty — он сам качает сервер ветки `new-engine`, ставит Carbon или Oxide и обновляет их.

Это движок, который Facepunch в своих постах называет [Rust Engine](https://rust.facepunch.com/news/skin-deep):
сервер лежит в ветке `new-engine`, а в файлах сервера он называется Ferrite.

## 🚀 Установка

Скопируйте шаблон одной командой:

```bash
git clone https://github.com/RobinPlay-2025/rust-template-ferrite.git
```

Откройте папку `rust-template-ferrite` в редакторе: Cursor, Windsurf, Antigravity или VS Code.

Готово — пишите плагины в `plugins/`! 💻🔥

## ✅ Проверка сборки

Этот шаг не обязательный. Он нужен, чтобы один раз убедиться, что шаблон собирается:

```bash
cd rust-template-ferrite
dotnet build rust-template.sln
```

Собираются только файлы `.cs` из папки `plugins/`.

## 🤖 Разработка с ИИ-агентом

Правила для агента уже лежат в шаблоне: главный файл — `AGENTS.md`, он же подключён для Cursor, Windsurf, Claude, Qwen и Copilot.
Агент создаёт плагин в `plugins/<ИмяПлагина>/<ИмяПлагина>.cs`, пишет конфиг и локализацию по образцу из `AGENTS.md` и проверяет сборку.
Главное отличие нового движка: типы движка находятся в пространстве имён `Ferrite`, поэтому в плагине всегда есть `using Ferrite;`.

## 📤 Установка плагина на сервер

Скопируйте `.cs` в `carbon/plugins` (Carbon) или `oxide/plugins` (Oxide) сервера. Фреймворк скомпилирует его при загрузке. 🦀
Папка `artifacts/` с результатом `dotnet build` нужна только для проверки в редакторе, на сервер её переносить не нужно.

## 🔄 Как обновляются библиотеки

GitHub делает это сам, раз в 6 часов. ⏰ Он проверяет, вышли ли новые версии Rust (ветка `new-engine`) и Carbon.
Если вышли, он скачивает сервер, обновляет библиотеки в репозитории и проверяет, что шаблон собирается.
Какие версии лежат сейчас, записано в `ferrite-version.json`.

📥 Чтобы получить обновление в своей копии шаблона, запустите `UpdateFerrite.bat`.
Он скачает свежие библиотеки и файлы шаблона с GitHub. Папка `plugins/` при этом не трогается.

🔒 Автоматика меняет только папки `bin/`, `carbon/managed/` и файл `ferrite-version.json`.
Папка `plugins/` остаётся нетронутой.

🛠️ Проверить вручную: вкладка **Actions** → слева **Sync Ferrite data** → кнопка **Run workflow**.

## 📁 Структура

| Путь | Назначение |
|------|------------|
| 📝 `plugins/` | Исходники плагинов, собирается только эта папка |
| 🤖 `AGENTS.md` | Правила для ИИ-агентов: как писать плагины под новый движок |
| 🎮 `bin/` | Игровые библиотеки Ferrite |
| 🧩 `carbon/managed/` | Библиотеки Carbon |
| 🧱 `oxide/.oxide/` | Библиотеки Oxide для Ferrite (ветка `ferrite` с downloads.oxidemod.com) |
| ⚙️ `FerriteCarbon.targets` / `FerriteOxide.targets` | Откуда сборка берёт библиотеки в каждой конфигурации |
| 🏷️ `ferrite-version.json` | Версии Rust, Carbon и Oxide, библиотеки которых лежат в репозитории |
| 🛠️ `tools/` | Скрипты проверки и обновления, ими пользуется автоматика на GitHub |
| 🔄 `UpdateFerrite.bat` | Скачивает обновление шаблона с GitHub и спрашивает фреймворк (Oxide / Carbon), папку `plugins/` не трогает |
| 📦 `artifacts/` | Результат сборки |

## 🧱 Конфигурации сборки

| Конфигурация | Фреймворк | Символ | Библиотеки |
|--------------|-----------|--------|------------|
| `FerriteCarbon` | Carbon (по умолчанию) | `CARBON` | `bin/` + `carbon/managed/` |
| `FerriteOxide` | Oxide | `OXIDE` | `bin/` + `oxide/.oxide/` |

Выбор фреймворка — через `UpdateFerrite.bat` (или `UpdateFerrite.ps1 -Framework Oxide|Carbon`):
он синхронизирует `.vscode/settings.json` и `FerriteFramework.props`, чтобы IDE и
`dotnet build` без явной конфигурации собирали выбранный фреймворк.

Установка Oxide на сервер: `tools/install-oxide-ferrite.ps1 -Destination <путь к серверу>`,
снятие библиотек в репозиторий: `tools/sync-oxide-references.ps1 -ServerPath <путь к серверу>`.

## 🔌 Рекомендуемые расширения

| Расширение | Назначение |
|------------|------------|
| **.NET Install Tool** | Установка и управление .NET SDK |
| **CSharpier** | Форматирование кода |
| **C# Dev Kit** | Подсказки, навигация и сборка |

> 💡 После установки расширений перезагрузите редактор.
