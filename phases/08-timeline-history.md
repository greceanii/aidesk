# Фаза 08 — Хронология задач, даты и provider resume

Объём: 1–3 дня. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Пользователь понимает, когда и что делал в сессии, и может продолжить прошлую работу агента; приложение не выдаёт догадки за точные границы задач.

## Зависимости

Жёсткие: 04 (события агентов), 05 (хранилище и журнал событий).

## Входные материалы

- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [UX.md](../UX.md)
- [TESTING.md](../TESTING.md)
- [SOURCES.md](../SOURCES.md)

## Шаги

- **08.1** Timeline сессии из сохранённого журнала: создание, запуски, ввод, вывод, события агента, exit, resume — с источником и надёжностью.
- **08.2** Полная дата / время / timezone в timeline и tooltip; короткая активность в popup. Чётко различать last output / last input / task event.
- **08.3** TaskInterval: начало / конец / длительность только из подтверждённых событий, elapsed по монотонным часам, метки надёжности; длительность процесса не выдаётся за время задачи.
- **08.4** Маркеры не вставляются в PTY grid; timeline / overlay живёт вне ANSI-controlled terminal surface.
- **08.5** Ручная заметка к задаче и её время; поиск по названиям / заметкам.
- **08.6** Provider resume: Claude — `claude --resume <providerSessionRef>` с исходным cwd; Codex — `codex resume <id>` при сохранённом идентификаторе. Новый Run, понятная ошибка; не путать с reattach.
- **08.7** Открытие истории, resume и reattach — разные события в timeline.
- **08.8** Fixtures: timezone change, DST, clock jump, stale events, resume недоступен.

## Проверки

- UTC display, timezone change, DST, clock jump, interval reliability.
- Alternate-screen CLI после timeline events остаётся визуально корректным.
- Resume проверяется отдельно по провайдеру в fixture-каталоге; недоступный resume даёт понятную ошибку.

## Выходные материалы

- Timeline, TaskInterval и provider resume
- Timestamp contract и resume limits в `CLI-INTEGRATION.md`
- `validation/08-timeline-history.md` и handoff

## Критерии завершения

- [ ] Полные даты и контекст доступны; даты примера заменены реальными событиями.
- [ ] Длительность задачи показана только при надёжном источнике, иначе явно unknown.
- [ ] Resume создаёт новый Run в исходном cwd и не выдаётся за reattach.
- [ ] Native timeline не ломает TUI.

Связанные критерии: A11, A17, A18 (длительность), A20.

## Не входит в фазу

- Скрытый parsing private transcript, точные статусы по ключевым словам или тишине.
- Автоматический resume всех сессий после перезапуска.
