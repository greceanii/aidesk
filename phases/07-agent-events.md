# Фаза 07 — Даты, история задач и достоверные статусы агентов

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–4 рабочих дня.

## Цель

Пользователь понимает, когда и что делал в сессии; приложение не выдаёт догадки за точные agent events.

## Зависимости и начало

Начинать после DONE: 06-git-worktrees. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/07-agent-events.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [UX.md](../UX.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)
- [RISKS.md](../RISKS.md)

## Пошаговая работа

1. Повторно проверить capabilities установленных Claude/Codex по официальным источникам; версии могли измениться после 00.
2. Финализировать ADR-005: какие hooks/events доступны в интерактивном режиме, как привязываются SessionID/RunID/provider reference.
3. Добавить adapter contract и локальный защищённый transport/identity. Hook installation только явно включаемая пользователем, без перезаписи существующих настроек.
4. Сделать fixtures для confirmed events, duplicate/out-of-order/stale events, reconnect и неизвестной версии.
5. Сохранять start/input/output/exit события независимо от adapter; user note/name позволяют восстановить контекст задачи даже при unknown.
6. Отображать полную дату/timezone в timeline и tooltip; короткую активность в popup. Чётко различать last output/input/task event.
7. Task-start/end/duration показывать только с надёжным источником, elapsed clocks и reliability labels; не считать длительность процесса временем задачи.
8. Не вставлять маркеры в PTY grid. Timeline/overlay живёт вне ANSI-controlled terminal surface.
9. Реализовать waiting/working/completed при достоверных событиях; unknown fallback без остановки terminal. Очередь внимания на confirmed events/user marks.
10. Добавить ручное переименование и заметку; auto-title только если существует проверенный источник без чтения private formats.
11. Реализовать provider resume при доказанной поддержке: новый Run, сохранённый reference/cwd, ошибка понятна; не путать с reattach.

## Проверки

- Events двух/нескольких runs не смешиваются; stale/duplicate не портят текущий статус.
- UTC display, timezone change, DST, clock jump, interval reliability.
- Alternate-screen CLI после timeline events остаётся визуально корректным.
- Оба provider adapters smoke либо документированное unknown; resume проверяется отдельно по провайдеру.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- AgentAdapters, timeline и очередь достоверного внимания
- Capability matrix с версией и источником каждого статуса
- ADR-005, timestamp contract и resume limits
- validation/07-agent-events.md и handoff

## Критерии завершения

- [ ] Полные даты и контекст доступны; даты примера заменены реальными событиями.
- [ ] Unknown показывается честно, task/Run lifecycle не смешиваются.
- [ ] События из другого run не меняют текущую сессию.
- [ ] Native timeline не ломает TUI; partial provider capabilities отражены в UX.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A17–A20; A11 дополнительно.

## Не входит в фазу

- Подмена TUI собственным app-server/SDK чатом ради событий.
- Скрытый parsing private transcript, точные статусы по keyword/тишине.

## Передача следующей сессии

Сохрани `handoffs/07-agent-events.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/07-agent-events.txt`.

