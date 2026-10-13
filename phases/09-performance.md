# Фаза 09 — Масштаб, ресурсы и оптимизация

Объём: 2–4 дня плюс soak. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Доказать умеренные накладные расходы приложения на полном масштабе и отсутствие роста ресурсов при длительной работе. Регрессии по ходу разработки уже отслежены perf-smoke; эта фаза — полный масштаб, soak и окончательные бюджеты.

## Зависимости

Жёсткие: 05, 06, 07, 08 (измеряется готовая функциональность).

## Входные материалы

- [PERFORMANCE.md](../PERFORMANCE.md)
- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [PRODUCT.md](../PRODUCT.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)
- [validation/perf-smoke.md](../validation/perf-smoke.md)

## Шаги

- **09.1** Проанализировать журнал perf-smoke: тренды и принятые отклонения прошлых фаз.
- **09.2** Воспроизводимый dataset 50 projects / 1000 saved sessions и fixture runtime профили P-A…P-F.
- **09.3** Зафиксировать Release build, Mac, output rate, scrollback, renderer count, метод RAM / CPU и process tree.
- **09.4** Измерить cold / warm start, popup search, far-tab switch p50 / p95, idle CPU, base RAM и per-session headless cost.
- **09.5** Профилировать MainActor, invalidation SwiftUI lists, terminal render surfaces, watcher / Git churn, I/O queues и поток событий AttentionCenter.
- **09.6** Исправлять измеренные узкие места: lazy list / tree, batching, disk segments, cache eviction; не делать преждевременную тотальную перепись.
- **09.7** Прогнать 30 PTY и split, затем расширенный 60 fixture PTY profile. Скрытые PTY продолжают drain.
- **09.8** 100 циклов create / run / close: descriptors / zombies и retained state, с учётом allocator RSS behavior.
- **09.9** 4–8-часовой soak с bounded output: RAM / disk / CPU drift и disk rotation behavior.
- **09.10** Принять или пересмотреть предварительные budgets по измерениям, записать причины и limits; обновить порог perf-smoke при необходимости.
- **09.11** При доступном сопоставимом workflow пользователя сравнить overhead PhpStorm. Без baseline — не заявлять численную экономию.
- **09.12** Сохранить сводку и краткий report с учётом helper и descendants; raw traces — локально в `validation/09-performance/raw/`. Повторить затронутые smoke после оптимизаций.

## Проверки

- P-A…P-F с фактическими результатами и сводкой raw measurement.
- UI отзывчив при пяти активных streams и 25 silent PTY.
- Невидимые сессии не замораживаются ради меньшего CPU.
- Нет устойчивой утечки retained objects / descriptors; архив и история bounded.

## Выходные материалы

- Нагрузочный harness / fixtures в `app/`
- `validation/09-performance.md` со сводкой; raw traces локально
- Уточнённые budgets и limits в `PERFORMANCE.md`
- Handoff

## Критерии завершения

- [ ] Сценарий 30 PTY / 1000 metadata прошёл и измерен на целевом Mac.
- [ ] Есть длительный soak, а не только минутный снимок.
- [ ] Расходы app / runtime / CLI разделены; RAM policy не зависит от полного размера архива.
- [ ] Предварительные latency / CPU goals достигнуты либо отклонения явно приняты; фаза не DONE с неразобранным критичным дефектом.

Связанные критерии: A14, A21–A23, A27, A33.

## Не входит в фазу

- Массовая платная AI-нагрузка, SIGSTOP / kill скрытых агентов.
- Заявление «в N раз легче» без сопоставимых измерений.
