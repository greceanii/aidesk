# Передача фазы 00 — среда, терминал, CLI, готовые продукты

Обновлено: 2026-10-13
Статус: DONE (условный GO)
Файл фазы: [phases/00-feasibility.md](../phases/00-feasibility.md)
Коммит начала фазы: 7e249ae
Последний коммит: итоговый «Phase 00: conditional GO …» (см. `git log`); промежуточные 8e8cd96, ffb8d0c, 8be9611
Фактические затраты: сессий — 1, дней — 1

## Шаги фазы

Источник истины для возобновления: следующая сессия продолжает с первого шага не в DONE. Статусы: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED только с причиной и согласованием).

| Шаг | Статус | Коммит / доказательство | Примечание |
|---|---|---|---|
| 00.1 | DONE | `validation/00-feasibility.md` § 00.1 | Среда подтверждена; SDK 26.2, swift-format 6.2.3; у обоих CLI есть глобальные пользовательские hooks |
| 00.2 | DONE | `validation/00-feasibility.md` § 00.2 | cmux запущен из временного каталога (RSS/CPU, checksum конфигов); Conductor / Superset — по документации |
| 00.3 | DONE | `decisions/ADR-008-build-vs-adopt.md` | Пользователь выбрал «своё приложение» |
| 00.4 | DONE | `experiments/phase-00/Spike` | AppKit-приложение SwiftPM, 2 pane, сессии владеют PTY + view; управляющий unix-socket для автоматизации |
| 00.5 | DONE | `tests/test_runtime.py` R01; raw `runtime-1.json` | SwiftTerm 1.99.0 (2dad6a1), MIT; 50 переключений: тот же PID/RunID, вывод без пропусков |
| 00.6 | DONE | `tests/test_runtime.py` R02–R10; raw `runtime-1..3.json` | Unicode, paste, alt screen, resize, Ctrl-C, copy, OSC, дерево процессов — PASS (Debug) |
| 00.7 | DONE | validation § 00.7; `tests/test_keybytes.py`, `tests/cli_input.py` | Найден дефект Ctrl+буква при русской раскладке в Codex; обход `ControlKeyNormalizer` проверен |
| 00.8 | DONE | validation § 00.8 | OSC 0/2/7/9/99/133/777/7501 и BEL доступны через API SwiftTerm |
| 00.9 | DONE | validation § 00.9; raw `claude-A-debug.log` | 5+5 запросов; hooks Codex доверены через `-c` без записи в config.toml |
| 00.10 | DONE | validation § 00.10; raw `hook-events.json` | Две одновременные сессии каждого CLI — события не смешиваются |
| 00.11 | DONE | validation § 00.11; raw `finder-ping.json` | Finder — PASS (двойной щелчок пользователя); Xcode — NOT_RUN (нет схемы / GUI-доступа) |
| 00.12 | DONE | validation § 00.12; raw `baseline-release-1..3.json` | 3 прогона; приложение отделено от потомков |
| 00.13 | SKIPPED | ADR-003 | Условие шага не наступило: блокирующего дефекта SwiftTerm нет |
| 00.14 | DONE | `decisions/ADR-002/003/005/006/008`, `STATUS.md` | Условный GO |

## Среда

- Dirty files / изменения других авторов: нет (рабочее дерево чистое на 7e249ae).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 ядер), 32 ГБ.
- Xcode / Swift / SDK / схема: Xcode 26.3 (17C529), Swift 6.2.4, MacOSX SDK 26.2, swift-format 6.2.3; схема spike — SwiftPM (см. «Запуск»).
- Engine / CLI versions: Claude Code 2.1.296 (`~/.local/bin/claude`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`); engine — см. 00.5.

## Реализовано

- Сравнение готовых продуктов (cmux запущен из временного каталога, Conductor / Superset — по документации) и ADR-008: пользователь выбрал своё приложение.
- Spike `experiments/phase-00/` (инструкция — `experiments/phase-00/README.md`): AppKit-приложение на SwiftPM, Swift 6 strict concurrency, `swift format lint` без замечаний, сборка без предупреждений. Сессия (`TerminalSession`) владеет `LocalProcessTerminalView` SwiftTerm 1.99.0; два pane прикрепляют / открепляют view. Управляющий unix-socket для автоматизации, hook-команда `AIDeskHook` и events-socket, `ControlKeyNormalizer` (Ctrl+буква при нелатинской раскладке), drop файлов, `FD_CLOEXEC` для socket-ов.
- Fixtures (`fixtures/`) и тесты (`tests/`): shell-матрица R01–R10, байты клавиш, матрица ввода CLI, наблюдение сигналов и hooks, Release baseline.
- Реальные Claude Code 2.1.296 и Codex 0.162.1 в fixture-каталоге: по 5 запросов. Hooks на один запуск для обоих CLI без изменения глобальной конфигурации; доверие hooks Codex через session flags (`scripts/codex_hooks.py`).
- ADR-002, ADR-003 (accepted), ADR-005, ADR-006 (proposed), ADR-008 (accepted); выводы перенесены в `CLI-INTEGRATION.md`, `ARCHITECTURE.md`, `RISKS.md` (Q01–Q03, Q08, Q14, Q16–Q18, Q21; новые Q22–Q24), `phases/02-terminal-runtime.md` (02.3, 02.6, 02.9), `phases/04-attention.md` (04.5, 04.6).

## Не реализовано

- 00.13 (libghostty) — SKIPPED по условию шага: блокирующего дефекта SwiftTerm нет; дефект раскладки имеет проверенный обход.
- NOT_RUN: запуск из Xcode (у spike нет Xcode-схемы, у агента нет GUI-доступа; схема — фаза 01); настоящий жест drag-and-drop из Finder и выделение мышью (тест вызывает тот же обработчик / меню, ручная проверка — фаза 02); стабильный idle cmux (окно приветствия с видео, закрыть без GUI-доступа нельзя); OSC 99 / 777 от CLI (оба CLI их не выдают; движок получает их от fixture).
- Спиннер заголовка Codex (~10 смен в секунду) и звуковые / iTerm-hooks пользователя в сессиях AIDesk — задачи фазы 04.

## Решения

- ADR-008 accepted: своё приложение. ADR-002 accepted: приложение владеет процессами и деревом потомков, provider resume. ADR-003 accepted: SwiftTerm 1.99.0 exact. ADR-005, ADR-006 — proposed (финал в 04 / 01).

Ответы пользователя на вопросы фазы (2026-10-13):

1. ADR-002: живые агенты после полного Quit / падения UI **не нужны** — принят предложенный дефолт (приложение владеет процессами, Quit предупреждает, после сбоя — provider resume).
2. Готовые продукты: **cmux можно скачать и запустить из временного каталога** без установки в `/Applications`; Conductor и Superset — сравнение по документации.
3. Реальные запросы к CLI: **до ~10 коротких запросов на каждый CLI** в fixture-каталоге.
4. Claude может записать доверие к fixture-каталогам в `~/.claude.json`; записи перечислить в отчёте. Codex — пытаться обойти запись в `~/.codex/config.toml` через `-c` с проверкой checksum.

## Проверки

Протокол: `validation/00-feasibility.md` (сырые данные `validation/00-feasibility/raw/`, вне Git).

- 00.2: таблица R01–R12 для cmux / Conductor / Superset; cmux — RSS / CPU, checksum глобальных конфигов до и после — PASS.
- 00.5–00.6: `python3 tests/test_runtime.py` — R01–R10 PASS (Debug). After the PR #1 review fixes: R01–R12 PASS with asserting R09 / R10 (validation § "PR #1 review fixes").
- 00.7: `python3 tests/test_keybytes.py`, `python3 tests/cli_input.py <session>` — матрица в протоколе; Codex Ctrl+буква — FAIL без обхода, PASS с `ControlKeyNormalizer`; Codex Cmd+V с изображением — FAIL (использовать Ctrl+V).
- 00.8–00.10: сигналы, флаги, hooks двух одновременных сессий каждого CLI — PASS (18/18 событий приняты).
- 00.11: запуск из Finder — PASS (ручной двойной щелчок пользователя); из Xcode — NOT_RUN.
- 00.12: Release baseline, 3 прогона — `python3 tests/baseline.py`.
- Глобальная конфигурация: checksum `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` совпадают с исходными.
- `swift format lint -r Sources Package.swift` — 0 замечаний; `swift build` (debug, release) — без предупреждений в коде spike.
- perf-smoke не требуется до фазы 02.

Побочные эффекты (разрешены пользователем или обычны для запуска CLI): `~/.claude.json` — запись доверия `/private/tmp/aidesk-fixtures/phase-00/proj-a`; сессии Claude / Codex сохранены в их обычных каталогах истории; cmux создал `~/.cmuxterm`, `~/.config/cmux`, `~/Library/Application Support/cmux` (13 МБ, включая helper Computer Use), `~/Library/Preferences/com.cmuxterm.app.plist` — не удалялись, можно удалить вручную. Осиротевшие MCP-процессы Codex, созданные тестами, завершены.

## Запуск и ручная проверка

```sh
cd /Users/macbook/Sites/aidesk/experiments/phase-00
scripts/make-app.sh release && scripts/launch-clean.sh
mkdir -p /private/tmp/aidesk-fixtures/phase-00/proj-a
python3 tests/test_runtime.py -
python3 scripts/spikectl.py quit
```

Fixture-каталоги: `/private/tmp/aidesk-fixtures/phase-00/` (`proj-a` — git с изменённым и неотслеживаемым файлом; `drop dir/кадр 1.png`). Реальные CLI — только в fixture-каталоге и только с ограниченными задачами.

## Следующие действия

Фаза 00 завершена с **условным GO**. Следующая готовая фаза — **01 foundation** (жёсткая зависимость 00 выполнена). Условия GO, которые должны войти в 01–02: SwiftTerm 1.99.0 exact (Q23), deployment target macOS 15.0 / arm64 / без sandbox (ADR-006, подтвердить в 01), нормализация Ctrl+буква и drop файлов в 02.6, завершение дерева потомков и `FD_CLOEXEC` в 02.9, launch profile по 00.11 в 02.3.

## Критерии завершения

- [x] Решение ADR-008 принято пользователем — своё приложение (2026-10-13).
- [x] Воспроизводимая terminal-интеграция и проверка обоих CLI, включая перенос строки и вставку изображений — spike + `tests/`, validation 00.4–00.10 (для Codex Ctrl+V — с обходом раскладки, Cmd+V не работает в Codex).
- [x] Движок выбран с версией и объяснением (ADR-003, SwiftTerm 1.99.0 / 2dad6a1); доступ к OSC / BEL подтверждён (00.8).
- [x] Привязка hooks к сессии без изменения глобальной конфигурации CLI подтверждена (00.10, checksum).
- [x] Политика process ownership решена (ADR-002, ответ пользователя).
- [x] Baseline отделяет UI от CLI (00.12); риски и ограничения перенесены в план (RISKS Q22–Q24, фазы 02 / 04).
