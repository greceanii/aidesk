# Spike фазы 00

Одноразовый эксперимент, не основа `app/`. Цель — проверить SwiftTerm, PTY, ввод, терминальные сигналы, hooks Claude / Codex на одну сессию и базовые замеры. Итоги — `validation/00-feasibility.md`, решения — `decisions/ADR-002/003/005/006/008`.

## Состав

| Путь | Что это |
|---|---|
| `Spike/` | SwiftPM: `SpikeApp` (AppKit, 2 pane, сессии владеют PTY + view SwiftTerm), `AIDeskHook` (hook-команда → unix-socket) |
| `Spike/Sources/SpikeApp/ControlKeyNormalizer.swift` | Обход Ctrl+буква при нелатинской раскладке в kitty-режиме (Codex) |
| `scripts/make-app.sh` | Сборка `build/AIDeskSpike.app` (`debug` / `release`), ad-hoc подпись |
| `scripts/launch-clean.sh` | Запуск с минимальным окружением, как из Finder (`env -i … open -n`) |
| `scripts/spikectl.py` | Клиент управляющего socket: `spikectl.py screen '{"name":"s1"}'` |
| `scripts/codex_hooks.py` | `-c` для hooks Codex на один запуск + доверие через `hooks/list` app-server |
| `fixtures/` | Детерминированные программы: байты клавиш, OSC/BEL, burst, alt screen, resize, Unicode, дерево процессов; `claude-hooks.json` для `--settings` |
| `tests/` | `test_runtime.py` (00.5–00.6), `test_keybytes.py`, `cli_input.py` (00.7), `watch.py`, `baseline.py` (00.12) |

## Запуск

```sh
cd experiments/phase-00
scripts/make-app.sh debug            # или release для замеров
scripts/launch-clean.sh              # окно spike, socket /private/tmp/aidesk-spike-$UID/control.sock
mkdir -p /private/tmp/aidesk-fixtures/phase-00/proj-a
python3 tests/test_runtime.py -      # shell fixtures, результат в stdout
python3 scripts/spikectl.py quit
```

Реальные Claude / Codex запускаются командой `start` с `"login": true` в fixture-каталоге; для Codex аргументы hooks даёт `scripts/codex_hooks.py`. Глобальные конфиги CLI не меняются. Окно spike открывается без активации; тест копирования (R08) кратко активирует приложение.
