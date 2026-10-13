# Фаза 05 — SQLite, сохранённые сессии и bounded история терминала

Объём: 2–3 дня. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Сохранить проекты, контекст, события и историю между запусками, не загружая весь архив в RAM. После фазы возможен полноценный dogfood.

## Зависимости

Жёсткие: 03. Если 04 уже DONE, её события сохраняются через журнал этой фазы; если нет — журнал готов принять их без изменения схемы.

## Входные материалы

- [DATA-MODEL.md](../DATA-MODEL.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [PERFORMANCE.md](../PERFORMANCE.md)
- [TESTING.md](../TESTING.md)

## Шаги

- **05.1** Versioned SQLite migrations основных сущностей; indexes по project / session / activity / sequence.
- **05.2** Repository / store и сериализация событий, короткие транзакции, writer ownership и согласованный backup.
- **05.3** Сохранять project / session / workspace / run / preferences, providerSessionRef, выбранную сессию и размеры панелей. Полный env и raw stdin не сохранять.
- **05.4** Журнал SessionEvent для runtime-событий и событий фазы 04 (источник, надёжность, sequence).
- **05.5** Disk transcript segments, bounded scrollback, квоты как настраиваемая политика; активная запись не удаляется.
- **05.6** Checkpoint / replay по возможностям engine; format / version guard и fallback. Не обещать точный screen restore без проверки.
- **05.7** Отдельное readonly открытие сохранённой истории; отделить его от живого Run, provider resume и runtime reattach.
- **05.8** Восстанавливать метаданные без автостарта CLI. Для потерянного runtime state показывать interrupted / unknown, не running по старому PID.
- **05.9** UTC и clock abstraction; события запуска / exit уже реальны, интервалы задач — фаза 08.
- **05.10** Отсутствующий segment, write denied и orphan tail после сбоя; важные ошибки отображаются.
- **05.11** Metadata search и тестовая база 1000 sessions; архивы загружаются частями.

## Проверки

- Пустая БД, migrations, upgrade старой схемы, rollback неудачной миграции.
- Restart: названия / пути / вкладки / providerSessionRef восстановлены, CLI не запущены самопроизвольно.
- Большой transcript превышает RAM scrollback: память ограничена, диск содержит ожидаемый output.
- Missing segment / write failure; Unicode paths и поиск по 1000 metadata.

## Выходные материалы

- SessionStore, миграции, журнал событий и TranscriptStore
- Документированный archive format / retention proposal
- Readonly history и корректный restore metadata
- ADR-004 дополнен; `validation/05-persistence-history.md` и handoff

## Критерии завершения

- [ ] После перезапуска восстановлены список / контекст / доступная история.
- [ ] История и resume в интерфейсе различимы.
- [ ] Архив не растёт в RAM без ограничения, потеря записи не скрывается.
- [ ] Миграции и отказы проверены; критерии dogfood описаны в handoff.

Связанные критерии: A08, A10, A11.

## Не входит в фазу

- Гарантированное выживание live processes после UI crash без отдельного runtime.
- Облачный бэкап, full AI context reconstruction, индексирование всех transcript.
