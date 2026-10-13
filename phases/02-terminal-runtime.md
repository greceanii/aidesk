# Фаза 02 — PTY, терминальный движок и управление процессами

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–4 рабочих дня.

## Цель

Надёжно запускать shell/Claude/Codex, отделив живой процесс от представления терминала.

## Зависимости и начало

Начинать после DONE: 01-foundation. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/02-terminal-runtime.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [PERFORMANCE.md](../PERFORMANCE.md)

## Пошаговая работа

1. Перенести проверенное решение spike в SessionRuntime и TerminalAdapter, не копируя экспериментальные global state.
2. Реализовать запуск с cwd/argv/launch profile, process groups, stdin/stdout, resize и exit handling.
3. Реализовать ограниченные I/O queues, drain невидимых PTY, корректный ANSI state и attach/detach одного renderer.
4. Запускать UI updates на MainActor; обработку потока и файловый I/O вынести из UI-потока.
5. Добавить стабильные SessionID/RunID; повторное появление View не создаёт новый Run.
6. Сделать shell, Claude, Codex launch profiles с диагностикой missing binary/cwd/permissions и Finder PATH.
7. Реализовать graceful stop отдельным действием, Ctrl-C input, process reaping и освобождение descriptors.
8. Подготовить runtime interface для выбранного ADR-002; helper реализуется только если входит в эту фазу по ADR, иначе продолжение после Quit не обещать.
9. Сохранить незавершённый terminal input и terminal grid при переключении; проверить alternate screen.
10. Добавить понятный run exited/interrupted/failed state и отсутствие фальшивых agent-status выводов.

## Проверки

- PTY fixtures: input, Unicode, alternate screen, resize, burst, silent idle, nonzero exit.
- Spawn child/grandchild и остановка: только собственная process group, без zombies/descriptors leak.
- 50 attach/detach циклов без нового PID и потери terminal state.
- Ограниченные реальные Claude/Codex smoke в fixture проектах и .app запуск из Finder.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- SessionRuntime и TerminalAdapter с реальными CLI
- Fixtures и интеграционные runtime tests
- Документированные stop/exit/PATH contracts
- validation/02-terminal-runtime.md и handoff

## Критерии завершения

- [ ] Shell и оба CLI интерактивно работают через PTY в заданном cwd.
- [ ] Скрытие renderer не останавливает и не блокирует агент.
- [ ] Input/resize/selection/Ctrl-C подтверждены, cleanup собственного runtime проверен.
- [ ] Ошибки запуска/завершения видны и не оставляют phantom running state.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A01–A04.

## Не входит в фазу

- Все UI-вкладки и общий список проектов.
- Task-completed по parsing output, вставка дат в ANSI stream.

## Передача следующей сессии

Сохрани `handoffs/02-terminal-runtime.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/02-terminal-runtime.txt`.

