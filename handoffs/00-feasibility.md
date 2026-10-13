# Передача фазы 00 — среда, терминал, CLI, готовые продукты

Обновлено: 2026-10-13
Статус: IN_PROGRESS
Файл фазы: [phases/00-feasibility.md](../phases/00-feasibility.md)
Коммит начала фазы: 7e249ae
Последний коммит: —
Фактические затраты: сессий — 1 (идёт), дней — 1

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
| 00.11 | TODO | | Запуск из Xcode / Finder, PATH |
| 00.12 | TODO | | Release baseline |
| 00.13 | TODO | | libghostty — только при блокирующем дефекте SwiftTerm |
| 00.14 | TODO | | ADR-002/003/005/006/008, GO / NO-GO |

## Среда

- Dirty files / изменения других авторов: нет (рабочее дерево чистое на 7e249ae).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 ядер), 32 ГБ.
- Xcode / Swift / SDK / схема: Xcode 26.3 (17C529), Swift 6.2.4, MacOSX SDK 26.2, swift-format 6.2.3; схема spike — SwiftPM (см. «Запуск»).
- Engine / CLI versions: Claude Code 2.1.296 (`~/.local/bin/claude`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`); engine — см. 00.5.

## Реализовано

## Не реализовано

## Решения

- ADR-008 accepted 2026-10-13: своё приложение (`decisions/ADR-008-build-vs-adopt.md`).

Ответы пользователя на вопросы фазы (2026-10-13):

1. ADR-002: живые агенты после полного Quit / падения UI **не нужны** — принят предложенный дефолт (приложение владеет процессами, Quit предупреждает, после сбоя — provider resume).
2. Готовые продукты: **cmux можно скачать и запустить из временного каталога** без установки в `/Applications`; Conductor и Superset — сравнение по документации.
3. Реальные запросы к CLI: **до ~10 коротких запросов на каждый CLI** в fixture-каталоге.
4. Claude может записать доверие к fixture-каталогам в `~/.claude.json`; записи перечислить в отчёте. Codex — пытаться обойти запись в `~/.codex/config.toml` через `-c` с проверкой checksum.

## Проверки

## Запуск и ручная проверка

## Следующие действия

## Критерии завершения
