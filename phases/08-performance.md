# Фаза 08 — Масштаб, ресурсы и оптимизация

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–4 рабочих дня плюс soak.

## Цель

Доказать умеренные накладные расходы приложения и отсутствие роста ресурсов при длительной работе.

## Зависимости и начало

Начинать после DONE: 07-agent-events. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/08-performance.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [PERFORMANCE.md](../PERFORMANCE.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [PRODUCT.md](../PRODUCT.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)

## Пошаговая работа

1. Создать воспроизводимый dataset 50 projects/1000 saved sessions и fixture runtime профили P-A…P-F.
2. Зафиксировать Release build, Mac, output rate, scrollback, renderer count, метод RAM/CPU и process tree.
3. Измерить cold/warm start, popup search, far-tab switch p50/p95, idle CPU, base RAM и per-session headless cost.
4. Профилировать MainActor, invalidation SwiftUI lists, terminal render surfaces, watcher/Git churn и I/O queues.
5. Исправлять измеренные узкие места: lazy list/tree, batching, disk segments, cache eviction; не делать преждевременную тотальную перепись.
6. Прогнать 30 PTY и split, затем расширенный 60 fixture PTY profile. Убедиться, что скрытые PTY продолжают drain.
7. Сделать 100 циклов create/run/close; проверить descriptors/zombies и retained state, учесть allocator RSS behavior.
8. Запустить 4–8-часовой soak с bounded output, записать RAM/disk/CPU drift и disk rotation behavior.
9. Принять или пересмотреть предварительные budgets на основании измерений, записать причины и limits.
10. При доступном сопоставимом workflow пользователя сравнить PhpStorm overhead. Если baseline не снят — не заявлять численную экономию.
11. Сохранить raw traces и краткий report с включением helper и descendants. Повторить affected smoke после оптимизаций.

## Проверки

- P-A…P-F с фактическими результатами и raw measurement.
- UI responsive при пяти активных streams и 25 silent PTY.
- Невидимые сессии не замораживаются ради меньшего CPU.
- No sustained retained-object/descriptor leak и bounded archive/history.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- Нагрузочный harness/fixtures в app
- validation/08-performance/ с report, raw measurements и traces
- Уточнённые budgets и limits в PERFORMANCE.md
- validation/08-performance.md и handoff

## Критерии завершения

- [ ] 30 PTY/1000 metadata сценарий прошёл и измерен на целевом Mac.
- [ ] Есть длительный soak, а не только минутный снимок.
- [ ] Расходы app/runtime/CLI разделены; RAM policy не зависит от полного размера архива.
- [ ] Предварительные latency/CPU goals достигнуты либо отклонения явно приняты и зафиксированы; фаза не DONE с неразобранным критичным дефектом.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A14, A21–A23, A27.

## Не входит в фазу

- Массовая платная AI-нагрузка, SIGSTOP/kill скрытых агентов.
- Заявление 'в N раз легче' без сопоставимых измерений.

## Передача следующей сессии

Сохрани `handoffs/08-performance.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/08-performance.txt`.

