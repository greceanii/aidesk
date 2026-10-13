# Фаза 11 — Установка, подпись и распространение

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 2–4 рабочих дня; внешние аккаунты/доступы отдельно.

## Цель

Опционально превратить локальную beta в удобно устанавливаемую и обновляемую macOS-сборку.

## Зависимости и начало

Начинать после DONE: 10-beta-acceptance. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/11-distribution.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [RISKS.md](../RISKS.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Пошаговая работа

1. Уточнить канал: только личная локальная сборка, приватный signed download или публичное распространение. App Store не подразумевается.
2. Финализировать ADR-006: macOS/CPU architectures, sandbox/access, signing entitlements и helper requirements.
3. Проверить существующие Developer ID/certificates без вывода секретов. Если нет — сохранить unsigned/local workflow, не покупать/создавать аккаунт самостоятельно.
4. Подготовить versioning, repeatable archive и .app/DMG packaging с dependency licenses.
5. Подготовить signing/notarization команды как reviewable build pipeline. Внешняя отправка/публикация — только при отдельной авторизации.
6. Выбрать update policy. Для личной версии допустимо ручное обновление; updater не обязателен.
7. Проверить upgrade предыдущей версии, migrations, rollback policy с несовместимой БД и backup.
8. Проверить путь с пробелами, Finder launch, доступ к проектам, CLI discovery и при наличии helper его корректное обновление.
9. Подготовить uninstall instructions: удалить приложение отдельно от пользовательской истории; helper stop/removal только явно.
10. Обновить release notes, version/build commands и STATUS; при ненужности распространения отметить DEFERRED с причиной.

## Проверки

- Чистая установка на целевой Mac и .app launch вне Xcode.
- Upgrade/rollback/backup без потери history/settings/drafts.
- Signing/notarization verification только если реально выполнены; иначе NOT_RUN.
- Helper compatibility и CLI PATH после update, если applicable.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- Repeatable packaging scripts и release checklist
- ADR-006 и руководство install/update/uninstall
- Подготовленная локальная сборка; external release только отдельно авторизованный
- validation/11-distribution.md и handoff

## Критерии завершения

- [ ] Канал распространения выбран, артефакт устанавливается и запускается.
- [ ] Данные сохраняются при update, ограничения rollback понятны.
- [ ] Licenses/entitlements документированы; невыполненная notarization не заявлена успешной.
- [ ] Фаза DONE или явно DEFERRED для личного использования.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A29.

## Не входит в фазу

- Публичная публикация без прямого запроса.
- App Store sandbox migration как незаметная настройка в конце разработки.

## Передача следующей сессии

Сохрани `handoffs/11-distribution.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/11-distribution.txt`.

