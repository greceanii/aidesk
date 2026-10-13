# Фаза 09 — Восстановление, отказы и жизненный цикл приложения

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–4 рабочих дня; отдельный runtime +1–2 недели, если выбран.

## Цель

Сделать закрытие/рестарт/сбой предсказуемыми и не терять метаданные, историю и ручные правки.

## Зависимости и начало

Начинать после DONE: 08-performance. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/09-recovery.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [TESTING.md](../TESTING.md)
- [RISKS.md](../RISKS.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Пошаговая работа

1. Прочитать ADR-002 и реализовать ровно выбранную lifecycle policy. Не вводить background helper без согласованного требования.
2. Базовый режим: close window не равен Quit; явный Quit предупреждает о живых процессах, cancel оставляет их работать, explicit stop корректно убирает descendants.
3. После UI crash/OS restart восстановить БД/историю и маркировать прерванные runs; provider resume отдельно по подтверждённому механизму.
4. Если выбран durable runtime: ownership/helper lifecycle, локальный IPC, session identity, reattach, duplicate-client prevention и recovery. Нельзя доказать ownership одним PID.
5. Согласовать backup/migrations/segments/checkpoint tails при аварии; несовместимый checkpoint имеет fallback.
6. Сделать disk-full/write-denied/missing archive runtime errors видимыми, bounded queues не переходят в бесконечную RAM.
7. Восстанавливать несохранённые editor drafts, если это принято для beta; external-file conflict не теряет ни пользовательский буфер, ни файл.
8. Проверить sleep/wake, смену timezone/часов, CLI crash, project/worktree moved/deleted.
9. Добавить local diagnostics export с версиями/метриками; история и env не прикладываются автоматически.
10. Если введён helper/новый archive format, повторить затронутые measurements фазы 08 и отметить изменение scope/сроков.

## Проверки

- Window close, Quit cancel/confirm, kill UI, sleep/wake и restart с ожидаемой политикой.
- Helper branch: UI crash→reattach к тому же Run, no duplicate process, корректное ownership/reap.
- Interrupted migration/write, corrupted tail/checkpoint, disk full и path unavailable.
- Dirty document restart/external conflict и отсутствие секретов в diagnostic report.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- Recovery/lifecycle implementation и ясный UX последствий
- Failure-injection fixtures/tests
- Обновлённые ADR и recovery runbook
- validation/09-recovery.md и handoff

## Критерии завершения

- [ ] Каждый lifecycle сценарий имеет проверенный ожидаемый результат.
- [ ] История/metadata/drafts восстанавливаются в пределах принятой политики.
- [ ] Live reattach не обещан в базовом режиме; если выбран — реально проверен.
- [ ] Отказы записи не маскируются, новые runtime costs измерены.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A10–A11, A13, A24–A25, A30 при выбранном режиме.

## Не входит в фазу

- Автоматический перезапуск всех CLI после system reboot.
- Незаметное сохранение осиротевших процессов как durable runtime.

## Передача следующей сессии

Сохрани `handoffs/09-recovery.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/09-recovery.txt`.

