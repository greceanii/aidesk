# Фаза 10 — Восстановление, отказы и жизненный цикл приложения

Объём: 2–4 дня; отдельный runtime +1–2 недели, если выбран. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Сделать закрытие / рестарт / сбой предсказуемыми и не терять метаданные, историю и ручные правки.

## Зависимости

Жёсткие: 05 (хранилище), 08 (provider resume), принятый ADR-002. Рекомендуется после 09, чтобы изменения lifecycle перепроверялись на измеренной базе.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [CLI-INTEGRATION.md](../CLI-INTEGRATION.md)
- [TESTING.md](../TESTING.md)
- [RISKS.md](../RISKS.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Шаги

- **10.1** Прочитать ADR-002 и реализовать ровно выбранную lifecycle policy. Не вводить background helper без согласованного требования.
- **10.2** Базовый режим: закрытие окна не равно Quit; явный Quit предупреждает о живых процессах, отмена оставляет их работать, явная остановка корректно убирает descendants.
- **10.3** После UI crash / OS restart восстановить БД / историю и маркировать прерванные runs; предложить provider resume по сохранённому providerSessionRef (фаза 08).
- **10.4** Если выбран durable runtime: ownership / helper lifecycle, локальный IPC, session identity, reattach, duplicate-client prevention и recovery. Ownership нельзя доказать одним PID.
- **10.5** Согласовать backup / migrations / segments / checkpoint tails при аварии; несовместимый checkpoint имеет fallback.
- **10.6** Disk-full / write-denied / missing archive видимы; bounded queues не переходят в бесконечную RAM.
- **10.7** Восстанавливать несохранённые editor drafts, если это принято для beta; внешний конфликт не теряет ни буфер, ни файл.
- **10.8** Sleep / wake, смена timezone / часов, CLI crash, project / worktree moved / deleted; транспорт событий (04) переживает перезапуск приложения.
- **10.9** Local diagnostics export с версиями / метриками; история и env не прикладываются автоматически.
- **10.10** Если введён helper / новый archive format, повторить затронутые измерения фазы 09 и отметить изменение объёма / сроков.

## Проверки

- Window close, Quit cancel / confirm, kill UI, sleep / wake и restart с ожидаемой политикой.
- Kill UI → перезапуск → resume Claude и Codex в исходном cwd в fixture-каталоге.
- Ветка helper: UI crash → reattach к тому же Run, нет дублирующего процесса, корректное ownership / reap.
- Interrupted migration / write, corrupted tail / checkpoint, disk full и path unavailable.
- Dirty document restart / external conflict и отсутствие секретов в diagnostic report.

## Выходные материалы

- Recovery / lifecycle implementation и понятный UX последствий
- Failure-injection fixtures / tests
- Обновлённые ADR и recovery runbook
- `validation/10-recovery.md` и handoff

## Критерии завершения

- [ ] Каждый lifecycle-сценарий имеет проверенный ожидаемый результат.
- [ ] История / metadata / drafts восстанавливаются в пределах принятой политики; resume доступен после сбоя.
- [ ] Live reattach не обещан в базовом режиме; если выбран — реально проверен.
- [ ] Отказы записи не маскируются, новые runtime costs измерены.

Связанные критерии: A10, A11, A13, A24, A25, A30 при выбранном режиме.

## Не входит в фазу

- Автоматический перезапуск всех CLI после system reboot.
- Незаметное сохранение осиротевших процессов как durable runtime.
