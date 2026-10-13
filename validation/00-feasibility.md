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

## 00.4–00.6 Spike и shell fixtures

Spike: `experiments/phase-00/` (инструкция — `experiments/phase-00/README.md`). SwiftPM-приложение AppKit (Swift 6 language mode, strict concurrency), окно с двумя pane. `TerminalSession` владеет `LocalProcessTerminalView` SwiftTerm (PTY-процесс + состояние терминала); pane только прикрепляет / открепляет view. Управление тестами — unix-socket `/private/tmp/aidesk-spike-<uid>/control.sock` (0600, JSON-строки), hook-события — `events.sock`. Сборка: `scripts/make-app.sh [debug|release]` → `build/AIDeskSpike.app` (ad-hoc подпись). Запуск для тестов — `scripts/launch-clean.sh` (`env -i … open -n`), см. 00.11.

Engine: **SwiftTerm 1.99.0** (тег, commit `2dad6a1e516f755bed77cf9bbd09455062f54758`, 2026-10-08), MIT. Это «preview before 2.0»: новый IO-конвейер (разбор вывода на фоновом потоке), kitty keyboard protocol, `observeOscEvents`, OSC 133, OSC 7501, bracketed paste. API 2.0 (без прямого доступа к `Terminal` из view) выбран сознательно, чтобы не мигрировать после фазы 01.

Команды: `python3 tests/test_runtime.py <out.json> [ids]` при запущенном spike. Сырые результаты: `raw/runtime-1.json` … `runtime-3.json`. Все прогоны — Debug-сборка. R09–R12 below are the results after the PR #1 review fixes (`raw/runtime-review-fixes.json`, Debug); before them R09 and R10 only recorded data and could not fail. The runner exits with status 1 when any check fails.

| ID | Проверка | Результат | Статус |
|---|---|---|---|
| R01 | 50 переключений view (pane 0 ↔ 1, периодически полностью скрыт) у `ticker.py` (строка каждые 100 мс) | PID и RunID не менялись; тики 1…48 без пропусков; view в окне после каждого шага | PASS |
| R02 | `burst.py 200000` (16,4 МБ) в никогда не показанной сессии, затем показать | PTY не блокировался: вывод разобран за 9,8 с (1,7 МБ/с, Debug); после показа на экране последние строки и `BURST-DONE`; Enter завершил процесс | PASS (скорость — см. 00.12) |
| R03 | `cat unicode.txt`: кириллица, CJK, emoji с ZWJ и флагом, combining, RTL, box drawing | Все строки на экране | PASS |
| R04 | Вставка многострочного текста при bracketed paste (`keybytes.py --bracketed`) | `ESC[200~ … ESC[201~`, перевод строки внутри — `0a` (LF) | PASS |
| R05 | Alternate screen (`altscreen.py`), скрыть / показать во время alt screen, выйти | Alt screen виден после повторного прикрепления; после выхода восстановлен normal buffer | PASS |
| R06 | Resize окна и явный `resize(cols:rows:)` при `winch.sh` | SIGWINCH доходит: 68×43 → 87×50 → 100×30 | PASS |
| R07 | Ctrl-C при `sleep 100` в zsh | Прерван только foreground-процесс, shell жив; `exit 3` → код 3 | PASS |
| R08 | Cmd+A, Cmd+C через меню Edit | Текст скопирован. Меню работает только при активном приложении (как у пользователя); тест активирует окно | PASS |
| R09 | `osc-emitter.sh`: OSC 0/2/7/9/52/99/777/133 and BEL, then the same codes inside a `cat` file | Asserted: every code arrives through `observeOscEvents`; titles and cwd through the delegate; BEL through the delegate proxy; codes from the `cat` file arrive too (source `terminalSignal`, not provider). OSC 52 read and write are denied and recorded, the clipboard stays unchanged, the payload is not stored | PASS |
| R10 | `spawn-tree.sh`: child, grandchild, and a process in its own process group; then terminate | Asserted: after SIGTERM to the leader, the leader, child and grandchild ended (SIGHUP when the PTY closes). The process in its own group survived and was killed by the test — the case ADR-002 covers | PASS |
| R11 | 2600 titles in one session (5202 signals, 2000 kept) | Signal numbers keep advancing after old records are dropped (`next` 5202, `dropped` 3507); the newest records are readable; negative `since` / `lastLines` are rejected without a crash | PASS |
| R12 | Drop of a path with newlines into `keybytes.py` (no bracketed paste) | Sent as `$'…\n…'` with no CR / LF bytes. The pre-fix build sent the newline as CR (Enter) | PASS |

Найдено и исправлено в spike: дескрипторы управляющих socket-ов наследовались дочерними процессами (у Codex в `lsof` были `control.sock` / `events.sock`) — добавлен `FD_CLOEXEC`. В фазе 02 все дескрипторы приложения должны быть CLOEXEC.

## 00.7 Ввод

### Байты клавиш (fixture `keybytes.py`, SwiftTerm 1.99.0)

Команда: `python3 tests/test_keybytes.py raw/keybytes.json`. События клавиш — настоящие `NSEvent` через `window.sendEvent` (путь AppKit → `TerminalView.keyDown`).

| Клавиши | Legacy (kitty выкл.) | kitty flags 1 | kitty flags 31 (с release) |
|---|---|---|---|
| Enter | `0d` | `0d` | `CSI 13u` |
| Shift+Enter | `0d` (неотличим от Enter) | `CSI 13;2u` | `CSI 13;2u` |
| Option+Enter | `ESC 0d` | `CSI 13;3u` | `CSI 13;3u` |
| Ctrl+J | `0a` | `CSI 106;5u` | то же |
| Tab / Shift+Tab | `09` / `CSI Z` | `09` / `CSI 9;2u` | — |
| Option+b (Meta) | `ESC b` | `CSI 98;3u` | — |
| Ctrl+C / Ctrl+V | `03` / `16` | `CSI 99;5u` / `CSI 118;5u` (латинская раскладка) | — |

Option как Meta включён по умолчанию (`optionAsMetaKey = true`). Claude Code включает kitty flags **5**, Codex — **7** (`keyboardEnhancementFlags` во время работы). SwiftTerm отвечает на XTVERSION строкой `SwiftTerm 1.99.0` (Claude определяет терминал по ней).

**Дефект нелатинской раскладки.** При активной русской раскладке SwiftTerm в kitty-режиме с флагом 4 (report alternate keys) кодирует Ctrl+C как `CSI 1089::99;5u` (1089 — кириллическая «с», 99 — base layout key). Это соответствует спецификации kitty, но Codex 0.162.1 не использует base layout key: Ctrl+C, Ctrl+U, Ctrl+J, Ctrl+V в Codex не работают. Claude Code base key понимает. Обход в spike — `ControlKeyNormalizer`: при Ctrl+буква, нелатинской текущей раскладке и включённом kitty-режиме приложение отправляет код латинской клавиши (`CSI 99;5u`, при флаге 2 — и release). Проверено: после обхода в Codex Ctrl+C очищает поле, Ctrl+J переносит строку, Ctrl+V вставляет изображение. Решение — ADR-003.

### Матрица Claude Code 2.1.296 и Codex CLI 0.162.1 в spike

Команда: `python3 tests/cli_input.py <session> raw/<cli>-input.json` (текст набирается в поле ввода CLI без отправки). Fixture-каталог `/private/tmp/aidesk-fixtures/phase-00/proj-a`. Русская раскладка активна; для Codex — с `ControlKeyNormalizer`.

| Ввод | Claude | Codex |
|---|---|---|
| Shift+Enter | перенос строки — PASS | перенос строки — PASS |
| Option+Enter | перенос — PASS | перенос — PASS |
| `\` + Enter | перенос, `\` удаляется — PASS | перенос, `\` остаётся в тексте — PASS |
| Ctrl+J | перенос — PASS | без обхода — FAIL (раскладка); с обходом — PASS |
| Вставка многострочного текста | 3 строки — PASS | 3 строки — PASS |
| Unicode (кириллица, emoji, CJK, combining) | PASS | PASS |
| Option+b (слово назад, Meta) | PASS | PASS |
| Изображение из буфера, Ctrl+V | `[Image #1]` — PASS | без обхода — FAIL (раскладка); с обходом — `[Image #1]` PASS |
| Изображение из буфера, Cmd+V (paste без текста) | `[Image #2]` — PASS | ничего не вставлено — FAIL (Codex не читает буфер при пустой вставке; использовать Ctrl+V) |
| Drag-and-drop PNG (путь с пробелом и кириллицей) | `[Image #3]` — PASS | `[Image #1]` — PASS |
| Drag-and-drop текстового файла | путь вставлен — PASS | путь вставлен — PASS |
| Shift+Tab | цикл режимов auto → manual → accept edits → plan — PASS | — |
| Ctrl+C | 1-й — очистка / подсказка, 2-й — выход, код 0 — PASS | с обходом: очистка, 2× — выход, код 0 — PASS |
| Resize | перерисовка без ошибок (R06 для shell; для CLI — визуально не проверено) | то же |

Drag-and-drop: SwiftTerm сам drop не принимает. Spike регистрирует `.fileURL` на pane и вставляет экранированные пути через `pasteText` (как Terminal.app / iTerm2: обратный слеш перед пробелом и спецсимволами, пробел в конце). Автоматический тест вызывает тот же обработчик напрямую; настоящий жест перетаскивания из Finder — NOT_RUN (нет GUI-доступа у агента), переносится в ручную проверку фазы 02.

`TERM` / `TERM_PROGRAM`: spike задаёт `TERM=xterm-256color`, `COLORTERM=truecolor`, `TERM_PROGRAM=AIDeskSpike`. Влияние: (а) Codex выбирает канал уведомлений по имени терминала (OSC 9 только для Ghostty / iTerm2 / Kitty / Warp / WezTerm, иначе BEL) — переопределяется на сессию `-c tui.notification_method="osc9"` без подмены `TERM_PROGRAM`; (б) Claude при `TERM_PROGRAM=iTerm.app` шлёт OSC 9 «Claude is waiting for your input», с `AIDeskSpike` — не шлёт ни OSC 9, ни BEL (канал — глобальная настройка `preferredNotifChannel` в `~/.claude.json`, через `--settings` не задаётся). На перенос строки `TERM_PROGRAM` не влияет: оба CLI сами включают kitty protocol.

Нужный keyboard protocol: kitty (CSI u) — поддержан SwiftTerm 1.99.0, оба CLI его включают. Legacy-режим тоже работает для переноса (Option+Enter, `\`+Enter), но Shift+Enter в legacy неотличим от Enter.

## 00.8 Терминальные сигналы

| Сигнал | Claude Code 2.1.296 | Codex 0.162.1 | Доступ приложения |
|---|---|---|---|
| OSC 0 / 2 (заголовок) | `-n <name>` → заголовок = имя; без `-n` — тема задачи («Ответ OK-B»), до первой задачи «Claude Code»; при выходе — пустой | имя каталога со спиннером (~10 смен в секунду во время работы, 48 смен за ход), после хода — «<тема> \| proj-a» | `setTerminalTitle` делегата + `observeOscEvents` |
| OSC 7501 (program status) | `state=idle` → `working` → `blocked:kind=permission:msg=<base64>` → `working` → `done`; при выходе `state=clear` | не выдаёт | `observeOscEvents` (код 7501), также `programStatusChanged` |
| OSC 9 | только при `TERM_PROGRAM=iTerm.app`: «Claude is waiting for your input» (idle_prompt) | при `-c tui.notification_method="osc9"`: в конце хода, текст = ответ агента | `observeOscEvents` |
| OSC 99 / 777 | не наблюдались | не наблюдались | fixture R09 — получены |
| BEL | не наблюдался | в конце хода при методе по умолчанию (BEL) | прокси делегата; SwiftTerm склеивает BEL в пределах 100 мс |
| OSC 7 (cwd) | не выдаёт | не выдаёт | для shell — `hostCurrentDirectoryUpdate` (fixture) |
| OSC 133 | не выдаёт | не выдаёт | fixture R09 — получены A/B/C/D |
| Запросы терминала | OSC 7501 `?`, XTVERSION | OSC 10/11 `?` (цвета) | SwiftTerm отвечает сам |

Вывод: приложение получает все нужные сигналы через API SwiftTerm. Для статуса Claude есть машинно-читаемый OSC 7501 (`working` / `blocked` / `done`) — это `terminalSignal`, а не provider hook. Текст OSC 9 Codex и `msg` OSC 7501 содержат пользовательские данные: хранить только факт события.

## 00.9 Интерактивные CLI и флаги

Fixture: `/private/tmp/aidesk-fixtures/phase-00/proj-a` (git, 1 изменённый и 1 неотслеживаемый файл). Запуск через login shell: `/bin/zsh -l -c 'exec "$@"' zsh <cli> <args…>` (PID shell = PID CLI). Реальных запросов: Claude — 5, Codex — 5 (лимит пользователя ~10).

| Флаг / возможность | Результат | Статус |
|---|---|---|
| `claude --session-id <uuid>` | `session_id` во всех hook payload = заданный UUID; providerSessionRef известен до запуска | PASS |
| `claude --resume <uuid>` | новый Run, SessionStart `source=resume`, тот же `session_id`; ответ «OK-A» из прошлого хода — контекст сохранён | PASS |
| `claude --settings <file>` (hooks) | hooks из файла **добавляются** к пользовательским: для каждого события выполнились и пользовательские (`~/.config/iterm2/cc-status`, `~/.agentdesk/hooks/send.sh`, `afplay`, плагин superpowers), и наш (debug-лог `raw/claude-A-debug.log`). Пользовательские hooks не отключаются (Q21) | PASS |
| `claude -n <name>` | имя в рамке ввода и в заголовке (OSC 0); переживает resume | PASS |
| Диалог доверия Claude | по умолчанию выбран «No, exit»; ответ записан в `~/.claude.json` (`projects["/private/tmp/aidesk-fixtures/phase-00/proj-a"].hasTrustDialogAccepted = true`) — с разрешения пользователя | PASS |
| `codex -c key=value` | hooks и доверие на один запуск: `-c hooks.<Event>=[{hooks=[{type="command",command=…}]}]` | PASS |
| Модель trust hooks Codex | доверие хранится как `hooks.state."<ключ>".trusted_hash`; Codex читает его и из `-c` (session flags). Hash вычисляет сам Codex: `codex app-server` → `hooks/list` (`scripts/codex_hooks.py`). Inline-таблица `-c 'hooks.state={…}'` обязательна: ключ содержит точку (`config.toml`), dotted-путь `-c` её режет. Итог — все наши hooks `trusted` без `--dangerously-bypass-hook-trust` и без записи в `config.toml` | PASS |
| Доверие проекту Codex | `-c 'projects={"<cwd>"={trust_level="trusted"}}'` — диалог не показан, `config.toml` не изменён | PASS |
| `codex resume <id>` | SessionStart `source=resume`, тот же id, ответ «OK-N» из прошлого хода | PASS |
| Codex daemon | у пользователя работает общий app-server daemon. С нашими `-c` агент и MCP-серверы — потомки процесса TUI, hooks получают окружение PTY в обоих режимах (по умолчанию и `--no-daemon`) | PASS |
| SessionEnd | Claude (Ctrl+C×2) и Codex (Ctrl+C×2): hook приходит до exit | PASS |
| Ресурсы | Claude в простое ≈210–220 МБ RSS на сессию, потомок `caffeinate`; Codex — потомки `node_repl`, `cua_node`, MCP-сервер mysql пользователя (`npm exec … mcp-server-mysql`) | замер |

**Сироты после SIGTERM / SIGHUP.** Claude после SIGTERM завершает всех потомков. Codex после SIGTERM (и после SIGHUP при выходе приложения) оставляет MCP-сервер пользователя в отдельной process group (`npm exec …` + `node`, ppid 1). При штатном выходе (Ctrl+C×2) Codex потомков завершает. Сироты, созданные тестами, завершены `kill -TERM -<pgid>`. Требование к фазе 02: перед остановкой снимать дерево потомков и их process groups, после выхода лидера завершать оставшиеся группы (с эскалацией).

Глобальная конфигурация: checksum `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` до фазы и после всех запусков совпадают.

## 00.10 Привязка событий к сессии

Hook-команда `AIDeskHook <provider> <event>` (часть bundle) читает JSON со stdin, добавляет `AIDESK_SESSION_ID` / `AIDESK_RUN_ID` из окружения PTY, отправляет одну строку в `AIDESK_EVENTS_SOCKET` (0600), ничего не пишет в stdout и всегда выходит с 0. Приложение принимает событие, только если пара SessionID / RunID существует и Run жив.

| Проверка | Результат | Статус |
|---|---|---|
| Claude A (resume) и Claude B одновременно, запросы отправлены одновременно | UserPromptSubmit / Stop каждой сессии пришли со своими SessionID, RunID и provider `session_id` (4211e31f… / 907d7b52…) | PASS |
| Codex N (`--no-daemon`) и Codex M (по умолчанию) одновременно | SessionStart / UserPromptSubmit / Stop со своими ID; id Codex — UUIDv7 с общим префиксом (01a1359a… / 01a1359b…), сравнивать целиком | PASS |
| Все события за прогон | 18 из 18 приняты, отвергнутых нет (`raw/hook-events.json`) | PASS |
| События Claude | SessionStart (startup / resume), UserPromptSubmit, PermissionRequest (≈2 с после отправки), Notification `permission_prompt` (≈6 с после PermissionRequest, по debug-логу), Stop, Notification `idle_prompt` (через 60 с простоя), SessionEnd | PASS |
| События Codex | SessionStart (на первом ходе, не при запуске), UserPromptSubmit, Stop, SessionEnd | PASS |

## 00.11 Запуск из Finder и из Xcode, PATH

| ID | Проверка | Результат | Статус |
|---|---|---|---|
| L01 | `open -n AIDeskSpike.app` из терминала (iTerm2 / Claude Code) | Приложение получило **всё окружение терминала** (PATH пользователя, `CLAUDECODE`, `CLAUDE_CODE_*`, `ITERM_*`, `TERM_PROGRAM`). Запуск из терминала не моделирует Finder | наблюдение |
| L02 | Настоящий запуск двойным щелчком в Finder (выполнил пользователь), `spikectl.py ping` | PATH `/usr/bin:/bin:/usr/sbin:/sbin`, LANG отсутствует, cwd `/`, SHELL `/bin/zsh`; 12 переменных (`COMMAND_MODE, HOME, LOGNAME, PATH, SHELL, SSH_AUTH_SOCK, TMPDIR, USER, XPC_FLAGS, XPC_SERVICE_NAME, __CFBundleIdentifier, __CF_USER_TEXT_ENCODING`), ppid 1 (`raw/finder-ping.json`) | PASS |
| L03 | `scripts/launch-clean.sh` (`env -i HOME USER LOGNAME SHELL TMPDIR PATH=/usr/bin:/bin:/usr/sbin:/sbin open -n`) | Тот же набор из 12 переменных, что и из Finder — используется для автоматических проверок | PASS |
| L04 | Обнаружение CLI из окружения Finder: `zsh -f -c`, `zsh -l -c`, `zsh -l -i -c` + `command -v` | без init: claude — нет, codex — нет (0,15 с); `-l`: claude — нет, codex — есть (0,55 с); `-l -i`: оба есть (1,47 с). `~/.local/bin` добавляется в `.zshrc`, Homebrew — в `.zprofile`. Одинаково при запуске из Finder и через `launch-clean.sh` | PASS |
| L05 | Запуск CLI через login shell: `zsh -l -c 'exec "$@"' zsh /abs/path/claude …` | Аргументы передаются отдельными словами, PID shell = PID CLI; так запускались все сессии Claude / Codex фазы | PASS |
| L06 | Запуск из Xcode | Spike — SwiftPM без Xcode-схемы, у агента нет GUI-доступа. Xcode передаёт приложению своё окружение (как L01 для терминала), поэтому приложение не должно полагаться на унаследованный PATH. Проверка — фаза 01 (схема) / 02 (A01) | NOT_RUN |

Выбранный способ обнаружения (ADR-006, `CLI-INTEGRATION.md`): PATH однократно получить из `zsh -l -i -c 'printf %s "$PATH"'` с кэшем и диагностикой; абсолютные пути CLI из `command -v` в том же shell с запасными путями (`~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`); LANG — из системной локали (у пользователя в iTerm2 `pt_BR.UTF-8`, spike по умолчанию `en_US.UTF-8`); переменные внешнего агента / терминала из окружения детей удалять.

## 00.12 Release baseline

Команда: `scripts/make-app.sh release && scripts/launch-clean.sh && python3 tests/baseline.py raw/baseline-release-N.json 30 60`, 3 прогона с перезапуском приложения (`raw/baseline-release-1..3.json`, `raw/baseline-repeats.log`). Среда: M2 Pro, macOS 15.7.4, питание от сети, обычные фоновые приложения пользователя запущены. Окно 1100×700 pt, видимый pane ≈68×43 ячеек, scrollback SwiftTerm по умолчанию. Прогрев 30 с, выборка 60 с. CPU = прирост CPU-времени процесса (`ps -o time`) / длительность выборки, 100% = одно ядро. RSS — `ps -o rss`; footprint — `task_info(TASK_VM_INFO).phys_footprint`. «Потомки» — сумма RSS всех дочерних процессов приложения.

| Этап | RSS приложения, МБ | Footprint, МБ | CPU приложения, % ядра | Потомки: число / RSS, МБ / CPU | Renderers (view в окне) |
|---|---|---|---|---|---|
| Пустое окно | 51,4 / 51,6 / 50,6 | 18,8 / 19,6 / 18,2 | 0,25 / 0,00 / 0,00 | 0 | 0 |
| 1 видимый zsh | 57,8 / 60,5 / 59,6 | 35,5 / 33,2 / 35,4 | 0,00 / 0,25 / 0,00 | 1 / 1,1 / 0 | 1 |
| 1 видимый + 10 скрытых `silent.sh` | 58,1 / 60,8 / 60,0 | 37,5 / 34,9 / 38,0 | 0,02 / 0,00 / 0,03 | 11 / 10,6–10,8 / 0 | 1 |

| Замер | Прогон 1 | Прогон 2 | Прогон 3 |
|---|---|---|---|
| Переключение (show + snapshot через control socket, 20 раз): p50 / p95 / max, мс | 2,3 / 9,8 / 40,5 | 3,3 / 17,0 / 25,0 | 3,3 / 8,1 / 20,9 |
| Скрытый burst 16,4 МБ (200 000 строк): время, МБ/с | 0,33 с, 50,3 | 0,44 с, 37,4 | 0,43 с, 37,9 |
| RSS приложения после burst, МБ | 72,5 | 75,3 | 73,1 |

Выводы: 10 скрытых живых PTY без вывода добавляют к приложению ≈0–3 МБ footprint и не дают измеримой CPU-нагрузки; каждый процесс shell — ≈1 МБ RSS. Для сравнения из 00.9: процесс Claude Code в простое ≈210–220 МБ RSS, т.е. расходы определяются CLI, а не оболочкой. Время переключения — круговой путь команды, не время отрисовки кадра (signposts — фаза 02/09). Debug-сборка разбирает поток в ~25 раз медленнее (1,7 МБ/с) — численные сравнения только на Release. Не измерено: 30 PTY, растущий scrollback, долгий поток (perf-smoke 02, P-B / P-D 09).

## Итог фазы 00

**Условный GO.** Своё приложение на SwiftTerm 1.99.0 технически реализуемо с настоящими Claude Code 2.1.296 и Codex CLI 0.162.1. Условия:

1. Нормализация Ctrl+буква при нелатинской раскладке в kitty-режиме (иначе Ctrl+C / Ctrl+V / Ctrl+J в Codex не работают) — фаза 02.6.
2. Завершение дерева потомков и process groups при остановке Run; `FD_CLOEXEC` на всех дескрипторах приложения — 02.9.
3. Launch profile по 00.11 (PATH из `zsh -l -i`, абсолютные пути, LANG, очистка переменных внешнего агента) — 02.3.
4. SwiftTerm 1.99.0 — preview перед 2.0: pinned exact, обновление отдельным изменением с повтором матриц 00.7 / 00.8.
5. Codex: вставка изображения только Ctrl+V; hooks доверяются через session flags — при изменении формата trust статус Codex становится unknown (ADR-005).

## Ограничения и NOT_RUN

- Запуск из Xcode — NOT_RUN (нет схемы и GUI-доступа); фаза 01 / 02.
- Настоящий жест drag-and-drop из Finder и выделение мышью — NOT_RUN (автотест вызывает тот же обработчик / пункт меню); ручная проверка в 02.
- Resize в TUI Claude / Codex проверен только отсутствием ошибок, без визуального осмотра.
- Стабильный idle cmux — не измерен (окно приветствия с видео).
- OSC 99 / 777 от реальных CLI не наблюдались (CLI их не выдают); движок их принимает (fixture R09).
- Все реальные CLI-проверки — на одной версии каждого CLI; фаза 04 перепроверяет.

## Повтор на финальном коде

Release-сборка финального коммита spike (с `ControlKeyNormalizer`, `FD_CLOEXEC`, `@MainActor KeyEvents`): `tests/test_runtime.py` — R01–R10 PASS (`raw/runtime-final-release.json`; скрытый burst 39,4 МБ/с); `tests/test_keybytes.py` (`raw/keybytes-final.json`) — при русской раскладке Ctrl+C в kitty-режиме теперь `CSI 99;5u` (без нормализации было `CSI 1089::99;5u`), остальные байты совпадают с таблицей 00.7. `swift format lint` — 0 замечаний; `swift build` debug и release — без предупреждений в коде spike.

## PR #1 review fixes (2026-10-13)

Fixes in the spike: signal and hook-event paging by sequence number (`BoundedLog`; positions stopped at 2000); OSC 52 denied in the delegate proxy and its payload not recorded; child environment strips exact outer-agent markers only (`InheritedEnvironment`); socket directories checked for owner and mode 0700, the events directory created too; drop paths with control characters quoted as `$'…'`; negative counts in control requests rejected; `processFailedToStart` ends the session with `launchError`; `ControlKeyNormalizer` uses `kUCKeyTranslateNoDeadKeysMask` and adds Alt only when Option is Meta; `KeyEvents` keeps Shift in `charactersIgnoringModifiers`. Tests: R09 / R10 assert, R11 / R12 added, R07 / R08 wait for the output line instead of the echoed command, clipboard restore in `finally`, sessions a check started are ended after it, non-zero exit on FAIL; `codex_hooks.py` stops a silent app-server after 20 s.

Verification (Debug build of the fixed spike):

- `swift format lint --strict -r Sources` — 0 findings; `scripts/make-app.sh debug` — no warnings in spike code.
- `python3 tests/test_runtime.py raw/runtime-review-fixes.json` — R01–R12 PASS, exit 0. Three runs went to one spike instance and R01 passed in each: no sessions are left behind.
- The new R09 and R12 against the pre-fix build — both FAIL (no clipboard signals; the dropped newline arrived as CR).
- Socket directory: a pre-created directory with mode 0777 is refused (no socket created in it); a missing events directory is created with mode 0700.
- `python3 tests/test_keybytes.py` (current layout) — the same bytes as `raw/keybytes-final.json` for all 45 keys; only the split into reads differs.
- Not repeated: real Claude / Codex requests, the Release baseline, the Russian-layout key run.
