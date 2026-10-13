# Фаза 02 — PTY, терминальный движок, процессы и perf-smoke

Объём: 2–4 дня. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Надёжно запускать shell / Claude / Codex, отделив живой процесс от представления терминала, и получить регрессионный замер производительности, которым пользуются все следующие фазы.

## Зависимости

Жёсткие: 01.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [PERFORMANCE.md](../PERFORMANCE.md)

## Шаги

- **02.1** Перенести проверенное решение spike в SessionRuntime и TerminalAdapter, не копируя экспериментальный global state.
- **02.2** Реализовать запуск с cwd / argv / launch profile, process groups, stdin/stdout, resize и exit handling.
- **02.3** Launch profiles shell / Claude / Codex: обнаружение бинарников вне PATH Finder (`~/.local/bin`, `/opt/homebrew/bin`), диагностика missing binary / cwd / permissions. По фазе 00: PATH из `zsh -l -i -c` (кэш), LANG из системной локали, запуск CLI через `zsh -l -c 'exec "$@"'` с абсолютным путём, Codex с `--no-daemon`; удалять из окружения переменные внешнего агента и терминала (`CLI-INTEGRATION.md`).
- **02.4** Окружение каждого Run: `AIDESK_SESSION_ID`, `AIDESK_RUN_ID`, `TERM` / `TERM_PROGRAM` по решению ADR-003; для Claude — заранее сгенерированный UUID для `--session-id`, сохраняемый как providerSessionRef.
- **02.5** Реализовать ограниченные I/O queues, drain невидимых PTY, корректный ANSI state и attach/detach одного renderer.
- **02.6** Клавиатура и вставка по матрице фазы 00: перенос строки в Claude и Codex, Option как Meta (настройка), вставка изображения и drag-and-drop пути без отправки Enter. Обязательно: нормализация Ctrl+буква при нелатинской раскладке в kitty-режиме (ADR-003, spike `ControlKeyNormalizer`); drop файлов реализует приложение (SwiftTerm не принимает drop); ручная проверка настоящего перетаскивания из Finder.
- **02.7** UI updates на MainActor; обработку потока и файловый I/O вынести из UI-потока.
- **02.8** Стабильные SessionID / RunID; повторное появление View не создаёт новый Run.
- **02.9** Graceful stop отдельным действием, Ctrl-C как ввод, process reaping и освобождение descriptors. По ADR-002: снимок дерева потомков и их process groups до остановки, завершение оставшихся групп после выхода лидера (Codex оставляет MCP-серверы); все дескрипторы приложения с `FD_CLOEXEC`.
- **02.10** Runtime interface пригоден для выбранного ADR-002; helper реализуется, только если входит в эту фазу по ADR, иначе продолжение после Quit не обещать.
- **02.11** Сохранять незавершённый terminal input и grid при переключении; проверить alternate screen.
- **02.12** Понятные состояния run exited / interrupted / failed без фальшивых agent-status выводов.
- **02.13** Создать `app/Scripts/perf-smoke.sh` по P-S (`PERFORMANCE.md`) и записать первую строку `validation/perf-smoke.md`.

## Проверки

- PTY fixtures: input, Unicode, alternate screen, resize, burst, silent idle, nonzero exit.
- Перенос строки, Option как Meta, вставка изображения и пути — для обоих CLI.
- Spawn child / grandchild и остановка: только собственная process group, без zombies / descriptors leak.
- 50 attach/detach циклов без нового PID и потери terminal state.
- Ограниченные реальные Claude / Codex smoke в fixture-проектах и запуск .app из Finder.
- perf-smoke выполняется одной командой и даёт строку журнала.

## Выходные материалы

- SessionRuntime и TerminalAdapter с реальными CLI
- Fixtures и интеграционные runtime tests
- Документированные stop / exit / PATH / env contracts
- `app/Scripts/perf-smoke.sh` и первая строка `validation/perf-smoke.md`
- `validation/02-terminal-runtime.md` и handoff

## Критерии завершения

- [ ] Shell и оба CLI интерактивно работают через PTY в заданном cwd, в том числе при запуске из Finder.
- [ ] Скрытие renderer не останавливает и не блокирует агент.
- [ ] Input / перенос строки / resize / selection / Ctrl-C подтверждены, cleanup собственного runtime проверен.
- [ ] Ошибки запуска / завершения видны и не оставляют phantom running state.
- [ ] perf-smoke работает и записан базовой строкой.

Связанные критерии: A01–A04, A33.

## Не входит в фазу

- Все UI-вкладки и общий список проектов.
- Статусы агентов (фаза 04), task-completed по parsing output, вставка дат в ANSI stream.
