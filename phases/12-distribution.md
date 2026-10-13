# Фаза 12 — Установка, подпись и распространение

Объём: 2–4 дня; внешние аккаунты / доступы отдельно. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Опционально превратить локальную beta в удобно устанавливаемую и обновляемую macOS-сборку.

## Зависимости

Жёсткие: 11.

## Вопросы пользователю до начала

1. Канал: только личная локальная сборка, приватный signed download или публичное распространение? App Store не подразумевается.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [TESTING.md](../TESTING.md)
- [RISKS.md](../RISKS.md)
- [ACCEPTANCE.md](../ACCEPTANCE.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Шаги

- **12.1** Зафиксировать канал распространения по ответу пользователя.
- **12.2** Финализировать ADR-006: macOS / CPU architectures, sandbox / access, signing entitlements и helper requirements.
- **12.3** Проверить существующие Developer ID / certificates без вывода секретов. Если их нет — сохранить unsigned / local workflow, не покупать и не создавать аккаунт самостоятельно.
- **12.4** Versioning, repeatable archive и .app / DMG packaging с dependency licenses.
- **12.5** Signing / notarization команды как reviewable build pipeline. Внешняя отправка / публикация — только при отдельной авторизации.
- **12.6** Update policy. Для личной версии допустимо ручное обновление; updater не обязателен.
- **12.7** Upgrade предыдущей версии, migrations, rollback policy с несовместимой БД и backup.
- **12.8** Путь с пробелами, Finder launch, доступ к проектам, CLI discovery, hook-команда и при наличии helper — его корректное обновление.
- **12.9** Uninstall instructions: удалить приложение отдельно от пользовательской истории; helper stop / removal только явно.
- **12.10** Release notes, version / build commands и `STATUS.md`; при ненужности распространения — DEFERRED с причиной.

## Проверки

- Чистая установка на целевой Mac и запуск .app вне Xcode.
- Upgrade / rollback / backup без потери history / settings / drafts.
- Signing / notarization verification только если реально выполнены; иначе NOT_RUN.
- Hook-команда, helper compatibility и CLI PATH после update, если применимо.

## Выходные материалы

- Repeatable packaging scripts и release checklist
- ADR-006 и руководство install / update / uninstall
- Подготовленная локальная сборка; external release только отдельно авторизованный
- `validation/12-distribution.md` и handoff

## Критерии завершения

- [ ] Канал распространения выбран, артефакт устанавливается и запускается.
- [ ] Данные сохраняются при update, ограничения rollback понятны.
- [ ] Licenses / entitlements документированы; невыполненная notarization не заявлена успешной.
- [ ] Фаза DONE или явно DEFERRED для личного использования.

Связанные критерии: A29.

## Не входит в фазу

- Публичная публикация без прямого запроса.
- App Store sandbox migration как незаметная настройка в конце разработки.
