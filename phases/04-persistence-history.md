# Фаза 04 — SQLite, сохранённые сессии и bounded история терминала

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–3 рабочих дня.

## Цель

Сохранить проекты, контекст и историю между запусками, не загрузив весь архив в RAM.

## Зависимости и начало

Начинать после DONE: 03-projects-tabs. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/04-persistence-history.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [DATA-MODEL.md](../DATA-MODEL.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [TESTING.md](../TESTING.md)

## Пошаговая работа

1. Создать versioned SQLite migrations основных сущностей; indexes по project/session/activity/sequence.
2. Реализовать repository/store и сериализацию событий, короткие транзакции, writer ownership и согласованный backup.
3. Сохранять project/session/workspace/run/preferences, выбранную сессию и размеры панелей. Полный env и raw stdin не сохранять.
4. Реализовать disk transcript segments, bounded scrollback, квоты как настраиваемую политику; не удалять активную запись.
5. Выбрать checkpoint/replay подход по возможностям engine; указать format/version guard и fallback. Не обещать точный screen restore без проверки.
6. Сделать отдельное readonly открытие сохранённой истории; отделить его от живого Run, provider resume и runtime reattach.
7. Восстанавливать метаданные без автостарта всех CLI. Для потерянного runtime state показывать interrupted/unknown, не running по старому PID.
8. Хранить UTC и clock abstraction; события запуска/exit уже реальны, детальные task events позже.
9. Обработать отсутствующий segment, write denied и orphan tail после сбоя; важные ошибки отображать.
10. Добавить metadata search и тестовую базу 1000 sessions; архивы загружать частями.

## Проверки

- Пустая БД, migrations, старый schema upgrade, rollback failed migration.
- Restart: названия/пути/вкладки восстановлены, CLI не запущены самопроизвольно.
- Большой transcript превышает RAM scrollback: memory bounded, диск содержит ожидаемый output.
- Missing segment/write failure; Unicode paths и 1000 metadata search.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- SessionStore, миграции и TranscriptStore
- Документированный archive format / retention proposal
- Readonly history и корректный restore metadata
- ADR-004 дополнен; validation/04-persistence-history.md и handoff

## Критерии завершения

- [ ] После перезапуска восстановлены список/контекст/доступная история.
- [ ] История и resume в интерфейсе различимы.
- [ ] Архив не растёт в RAM без ограничения, потеря записи не скрывается.
- [ ] Миграции и failures проверены; критерии раннего dogfood описаны.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A08, A10–A11.

## Не входит в фазу

- Гарантированное выживание live processes после UI crash без отдельного runtime.
- Облачный бэкап, full AI context reconstruction, индексирование всех transcript.

## Передача следующей сессии

Сохрани `handoffs/04-persistence-history.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/04-persistence-history.txt`.

