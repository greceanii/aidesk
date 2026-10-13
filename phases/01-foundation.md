# Фаза 01 — Структура приложения, сборка и тестовая основа

Статус берётся из `../STATUS.md`, а не из этого шаблона. Оценка: 1–2 рабочих дня.

## Цель

Создать независимый нативный проект, который воспроизводимо собирается и проверяется в новых сессиях.

## Зависимости и начало

Начинать после DONE: 00-feasibility. Прочитать соответствующие отчёты в handoffs/.

Обязательны `../AGENTS.md`, `../START-HERE.md`, `../STATUS.md`, `../PRODUCT.md`, `../decisions/INDEX.md`. При продолжении сначала прочитай `../handoffs/01-foundation.md`, если он существует, и проверь его соответствие реальному коду.

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Пошаговая работа

1. Проверить GO фазы 00, прочитать ADR и реальные требования SDK. Не начинать при NO-GO.
2. Создать app/ как самостоятельный Git-репозиторий, проверить отсутствие существующего кода прежде инициализации. Не выполнять Git в соседних продуктах.
3. Создать Xcode project/scheme и небольшое Core-разделение по ARCHITECTURE. Настроить bundle identifier, deployment target и pinned dependencies.
4. Определить domain IDs и независимые интерфейсы SessionRuntime, TerminalAdapter, SessionStore, AgentAdapter, FileWorkspace, GitService; не реализовывать пустые слои ради количества пакетов.
5. Создать базовое окно SwiftUI и мост AppKit с устойчивым ownership для terminal host.
6. Добавить test targets для domain и UI, fixture process runner, dependency injection для часов/путей и данных.
7. Выбрать SQLite wrapper на основании migration/compatibility потребностей; оформить ADR-004. Не писать все миграции до фазы 04.
8. Сделать Debug/Release build и минимальный запуск .app. Зафиксировать фактические команды, scheme и destination в app/docs/BUILD.md.
9. Добавить app/AGENTS.md и CLAUDE.md со ссылкой на внешний комплект и локальными командами; записать scope репозитория и logs исключения.
10. Проверить .gitignore для build artifacts, пользовательских данных и секретов. Обновить STATUS с реальными путями и версиями.

## Проверки

- Сборка Debug и Release фактической схемы.
- Unit test core identifiers/state и UI smoke запуска окна.
- Чистая проверка dependency resolution по pinned versions.
- Запуск приложения из Finder без IDE; первоначальная shell-диагностика без секретов.

Не подменять NOT_RUN статусом PASS. Точные команды зависят от фактической схемы/среды и сохраняются в протоколе. Работать с тестовыми путями, не пользовательскими production-проектами.

## Выходные материалы

- app/ с воспроизводимым Xcode-проектом, dependency lock и test targets
- app/docs/BUILD.md и инструкции агентов
- ADR-004 и обновлённые STATUS/ARCHITECTURE
- validation/01-foundation.md и handoff

## Критерии завершения

- [ ] Новая сессия может собрать приложение по сохранённой инструкции.
- [ ] Tests запускаются и имеют фактический результат.
- [ ] Домен не зависит от UI, runtime ownership совместим с ADR-002.
- [ ] Нет реальных пользовательских данных/токенов в репозитории.
- [ ] Обновлены STATUS, handoff, validation, затронутые ADR/контракты и строки ACCEPTANCE.

Связанные критерии: A01 (первичная сборка).

## Не входит в фазу

- Функциональная terminal runtime реализация следующей фазы.
- Подпись для распространения, updater, сервер или мобильный target.

## Передача следующей сессии

Сохрани `handoffs/01-foundation.md` по TEMPLATE с фактическим revision/dirty files, командами, PASS/FAIL/NOT_RUN и первым следующим действием. Если работа частичная — статус IN_PROGRESS. Не начинай следующую фазу автоматически. Готовое задание: `prompts/01-foundation.txt`.

