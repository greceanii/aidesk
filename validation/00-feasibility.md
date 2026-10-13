# Протокол проверки 00 — среда, терминал, CLI, готовые продукты

Дата: 2026-10-13. Коммит начала фазы: 7e249ae.
Сырые данные: `validation/00-feasibility/raw/` (вне Git).

## 00.1 Среда

Команды: `sw_vers`, `uname -m`, `sysctl machdep.cpu.brand_string hw.memsize hw.ncpu`, `xcodebuild -version`, `swift --version`, `xcrun --show-sdk-version`, `swift format --version`, `claude --version`, `codex --version`, `git --version`, `which -a claude codex tmux`, `launchctl getenv PATH`. Конфиги авторизации и env целиком не печатались; у файлов конфигурации CLI читались только имена ключей.

| Параметр | Значение |
|---|---|
| Mac | Apple M2 Pro, 12 ядер, 32 ГБ RAM, arm64; питание от сети |
| macOS | 15.7.4 (24G517) |
| Xcode | 26.3 (17C529), `/Applications/Xcode.app/Contents/Developer` |
| Swift | Apple Swift 6.2.4 (swiftlang-6.2.4.1.4), target `arm64-apple-macosx15.0` |
| SDK | MacOSX 26.2 (`xcrun --show-sdk-version`) |
| swift-format | 6.2.3 (`swift format`, из toolchain) |
| Shell | `/bin/zsh`; есть `~/.zprofile`, `~/.zshrc`, `~/.profile`, `~/.bash_profile`; нет `~/.zshenv`, `~/.zlogin` |
| Locale терминала пользователя | `LANG=pt_BR.UTF-8`; терминал пользователя — iTerm2 (`TERM_PROGRAM=iTerm.app`, `TERM=xterm-256color`) |
| Claude Code | 2.1.296, `~/.local/bin/claude` → `~/.local/share/claude/versions/2.1.296` (нативная сборка) |
| Codex CLI | 0.162.1, `/opt/homebrew/bin/codex` → `/opt/homebrew/Caskroom/codex/0.162.1/bin/codex` (Mach-O arm64, Homebrew cask) |
| Git | 2.52.0 (`/opt/homebrew/bin/git`), также `/usr/bin/git` |
| Node | 25.2.1 (`/opt/homebrew/bin/node`) — для CLI не требуется (оба CLI — нативные бинарники) |
| tmux | не установлен |
| `launchctl getenv PATH` | пусто: launchd не задаёт PATH для GUI-приложений. Проверка фактического PATH приложения из Finder — 00.11 |

Обнаруженное окружение CLI, важное для дальнейших шагов (только имена ключей, без значений):

- `~/.claude/settings.json` содержит пользовательские hooks на события Notification (3 группы), PermissionRequest, PostToolUse (2), PreCompact, PreToolUse (2), SessionEnd (2), SessionStart (2), Stop (3), StopFailure, SubagentStop (2), UserPromptSubmit (2), а также `statusLine`, `enabledPlugins`, `remoteControlAtStartup`. Рядом — резервная копия `settings.json.agentdesk-backup-2026-05-17…`: ранее какой-то инструмент «agentdesk» менял глобальные настройки.
- `~/.codex/config.toml` содержит `notify`, таблицу `[projects."…"]` с `trust_level` (в том числе `/Users/macbook`), `[hooks.state."<источник>:<событие>:<группа>:<обработчик>"] trusted_hash` — так Codex хранит доверие к hooks. `~/.codex/hooks.json`: SessionStart, UserPromptSubmit, PreToolUse, PermissionRequest, PostToolUse, Stop; рядом backup `hooks.json.agentdesk-backup-2026-05-23…`.
- Claude 2.1.296 имеет фоновые сессии (`--bg`, `claude agents`, `attach`, `stop`); Codex 0.162.1 по умолчанию использует общий фоновый app-server daemon (`--no-daemon`, `codex agents`, feature `daemon_auto_start=true`). Это влияет на ADR-002 (кто владеет агентом) — проверяется в 00.9.
- Codex: feature `hooks` stable/true; флаг `--dangerously-bypass-hook-trust` есть (не использовать по плану).

Итог 00.1: PASS. Данные `STATUS.md` подтверждены; уточнены SDK 26.2, swift-format 6.2.3, способ установки CLI, наличие пользовательских hooks в обоих CLI.

## 00.2 Сравнение готовых продуктов

Источники (2026-10-13): README и исходники cmux на GitHub (`manaflow-ai/cmux`, релиз v0.65.1 от 2026-10-12), cmux.com/docs; conductor.build (`llms-full.txt`, pricing); github.com/superset-sh/superset (README, `apps/desktop/package.json`, desktop-v1.37.0), docs.superset.sh. Описания вендоров — маркетинговые; ниже помечено, что проверено запуском.

Запуск: только cmux v0.65.1 (`cmux-macos-arm64.dmg`, sha256 `99295c3a…b233ce`, подпись Developer ID Manaflow, Inc., notarized), скопирован из DMG во временный каталог сессии и запущен оттуда, без `/Applications`. Conductor и Superset не запускались (решение пользователя: только документация; обоим нужен аккаунт).

Ограничение проверки: у процесса агента нет прав Screen Recording и Apple Events (`screencapture` → «could not create image from window», `System Events` → -1743), а socket cmux принимает только процессы, запущенные внутри cmux. Поэтому интерфейс cmux визуально не осмотрен; функции cmux ниже установлены по документации и исходному коду, ресурсы — измерением процесса.

### Требования R01–R12

Обозначения: **есть** / **частично** / **нет** / **?** (нет данных).

| Требование | cmux 0.65.1 | Conductor 0.90 | Superset desktop 1.37 |
|---|---|---|---|
| R01 только macOS desktop | **есть**: нативный Swift/AppKit + libghostty (также iOS-приложение и облако — лишнее) | **есть**: Mac-приложение, закрытый код | **частично**: Electron 41 + React, macOS и Linux |
| R02 настоящие Claude / Codex / shell | **есть**: обычные терминалы libghostty; для Claude / Codex — wrapper в PATH терминала | **частично**: основной интерфейс — собственный чат (composer); терминал-вкладки и «Big Terminal Mode» есть | **есть**: xterm.js 6 + node-pty, «any CLI agent» |
| R03 много проектов и сессий, без жёсткого лимита | **есть**: workspaces, группы, окна | **есть** | **есть** |
| R04 сессии горизонтальными вкладками в строку | **частично**: проекты — вертикальный sidebar (workspaces); внутри pane — горизонтальная строка surfaces (вкладок). Близко к макету, но модель «вкладки на pane», а не «на проект» | **нет / ?**: workspace = задача с чатом | **частично**: вертикальный sidebar workspaces; вкладки терминалов внутри workspace (⌘T) |
| R05 все вкладки через popup / список | **частично**: command palette, ⌃1–9; поведение строки при переполнении не описано | **?** | **частично**: command palette |
| R06 терминал — основная область | **есть** | **нет**: основная область — чат и diff | **частично**: терминал + Changes + браузер; есть «rich prompt editor» ⌘I |
| R07 дерево проекта рядом, скрываемое | **есть**: правый sidebar «Files», ⌥⌘B (`Sources/RightSidebarMode.swift`, `FileExplorer*.swift`) | **?** (не найдено в документации) | **есть**: file explorer |
| R08 просмотр файла, редкое редактирование | **частично**: предпросмотр файла (`FileExplorerPreviewCoordinator`); редактирование не подтверждено | **частично**: правки в diff viewer | **есть**: встроенный редактор |
| R09 общая папка **и** отдельные worktree | **частично**: любая папка как workspace; собственного управления worktree нет (worktree создаёт сам CLI, например `claude -w`) | **нет**: каждый workspace — отдельный worktree; корень репозитория — только «Spotlight testing» | **нет**: workspaces проекта — всегда worktree; общая папка — только «session» без проекта |
| R10 полная дата / время выполненного в сессии | **нет / ?**: восстановление layout и scrollback, Vault сессий; дат задач в документации нет | **частично**: история чатов | **частично**: board / list по состоянию, история промптов |
| R11 умеренные ресурсы, нет постоянной фоновой нагрузки | **? (измерено частично)**: см. ниже; телеметрия PostHog в бандле; при первом запуске сам установил helper «cmux Computer Use.app» | **?** | **? / хуже по устройству**: Electron + фоновый daemon терминалов |
| R12 поиск файлов, изменения, git diff | **есть**: Find in directory ⌘⇧F, diff viewer (`DiffViewer*.swift`, `cmux-diff-sidecar`) | **есть**: diff viewer, checks, PR flow | **есть**: Changes (side-by-side / inline, against main / unstaged), поиск |
| Главная боль: кто ждёт ответа | **есть**: кольцо на pane, подсветка вкладки, панель уведомлений, ⌘⇧U к последнему непрочитанному; OSC 9/99/777 и hooks | **?** | **есть**: статусы working / waiting, звук, бейдж Dock |
| Hooks без изменения глобального конфига | **частично**: Claude — wrapper добавляет `--session-id` и `--settings` только для запуска; Codex — `-c hooks.<event>=…` **плюс `--dangerously-bypass-hook-trust`** (отключает проверку доверия для всех hooks процесса), либо `cmux hooks codex install` в глобальный конфиг | — | **нет**: устанавливает hooks и wrappers в конфиг каждого агента |
| Живые процессы после Quit | нет по умолчанию; opt-in `cmux local-tmux` (нужен tmux); resume агентов по сохранённому session ID | — | да: фоновый daemon терминалов |
| Лицензия / цена | GPL-3.0-or-later (приложение); серверные части BUSL-1.1; бесплатно | проприетарная; Free для локальной работы, Pro $50/мес; ToS запрещает reverse engineering | Elastic License 2.0 (source-available); free tier, Pro для удалённого доступа / mobile / automations; аккаунт |

### cmux: оценка для форка

- Код: ~2 700 Swift-файлов только в `Sources/` (21 000 файлов в репозитории: Swift, Zig (ghostty), Rust, TypeScript, Go, Python), Xcode-проект + workspace, vendored ghostty. Последний push — сегодня, релизы почти ежедневно. Включает облако, iOS, браузер, computer use, телеметрию.
- Качество: обширные тесты (`cmuxTests`, `cmuxUITests`, `cmuxCLITests`, `tests_v2`), подробные комментарии в wrapper-скриптах, собственные skills/AGENTS для агентов. Не соответствует нашим правилам «короткие модули, понятные не-Swift-специалисту» по объёму.
- Сложность добавления недостающего: горизонтальные вкладки уже есть как surfaces; «проект = workspace» близко; дерево, diff, поиск есть; не хватает дат / истории задач (R10) и общей папки + worktree как явной модели (R09). Технически — недели, но главная цена форка — постоянное слияние с очень быстрым upstream и сборка libghostty (Zig).
- Ценно как источник решений при любом выборе: wrapper Claude с `--session-id` + `--settings` (наш план ADR-005 совпадает), слоение Codex hooks через `-c`, OSC 9/99/777, политика «socket только для процессов внутри приложения».

### cmux: измерения пробного запуска

Release v0.65.1, `open -n` из временного каталога, 2 workspace (один — `/private/tmp/aidesk-fixtures/phase-00/proj-a`), shell в простое.

| Метрика | Значение |
|---|---|
| RSS main process через 20 с | 177 МБ (`ps -o rss`) |
| phys_footprint | 155 МБ, peak 226 МБ (`footprint -p`) |
| Shell в каждом терминале | `login` 3,5 МБ + `zsh` 1,1 МБ |
| Доп. процессы | `cmux-paste-text-worker` 2 МБ; `cmux-cua serve` (helper Computer Use) 17 МБ, ppid 1 |
| CPU в простое | 7,3 с CPU за 30 с (через 1 мин после старта), 15,3 с за 60 с (через 4 мин) ≈ **25% ядра**. В `sample` активны потоки AVPlayer / coremedia: открыто окно приветствия с видео. Закрыть его без GUI-доступа нельзя, поэтому **стабильный idle cmux не измерен** |

После завершения (`kill -TERM` тестового процесса) все процессы cmux, включая helper, завершились. Checksum `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` до и после — совпадают. Созданы собственные данные cmux (не удалялись, можно удалить вручную): `~/.cmuxterm`, `~/.config/cmux`, `~/Library/Application Support/cmux` (13 МБ, включая helper), `~/Library/Preferences/com.cmuxterm.app.plist`.

Итог 00.2: таблица готова. cmux закрывает главную боль и большую часть R01–R12 при близкой компоновке; Conductor и Superset противоречат R09 (только worktree) и частично R06 / R01. Решение — ADR-008.
