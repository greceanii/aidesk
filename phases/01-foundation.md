# Фаза 01 — Структура приложения, сборка и качество кода

Объём: 1–2 дня. Статус — в `../STATUS.md`. Общий порядок работы — `../START-HERE.md`.

## Цель

Создать нативный проект в `app/`, который воспроизводимо собирается, проверяется линтером и тестами в новых сессиях.

## Зависимости

Жёсткие: 00 (GO или условный GO; ADR-008 — «своё приложение» или «форк»).

## Входные материалы

- [ARCHITECTURE.md](../ARCHITECTURE.md)
- [DATA-MODEL.md](../DATA-MODEL.md)
- [TESTING.md](../TESTING.md)
- [decisions/INDEX.md](../decisions/INDEX.md)

## Шаги

- **01.1** Проверить GO фазы 00, прочитать ADR и реальные требования SDK. Не начинать при NO-GO. При ADR-008 «форк» — адаптировать шаги под структуру форка и записать отличия в handoff.
- **01.2** Создать `app/` внутри репозитория (ADR-007; без отдельного `git init`). Перенести из `experiments/phase-00/` только проверенные решения, без экспериментального global state.
- **01.3** Создать Xcode project / scheme и небольшое Core-разделение по `ARCHITECTURE.md`. Настроить bundle identifier, deployment target (ADR-006) и pinned dependencies.
- **01.4** Включить Swift 6 language mode со строгой проверкой конкурентности; настроить `swift format` (конфигурация в `app/.swift-format`) и команду `swift format lint`.
- **01.5** Определить domain IDs и независимые интерфейсы SessionRuntime, TerminalAdapter, SessionStore, AgentAdapter, AttentionCenter, FileWorkspace, GitService; не реализовывать пустые слои ради количества пакетов.
- **01.6** Создать базовое окно SwiftUI и мост AppKit с устойчивым ownership для terminal host.
- **01.7** Добавить test targets для domain и UI, fixture process runner, dependency injection для часов / путей / данных.
- **01.8** Выбрать SQLite wrapper по migration / compatibility потребностям; оформить ADR-004. Не писать все миграции до фазы 05.
- **01.9** Сделать Debug / Release build и минимальный запуск .app. Зафиксировать фактические команды build / test / lint / run, scheme и destination в `app/docs/BUILD.md` и `STATUS.md`.
- **01.10** Добавить `app/AGENTS.md` и `app/CLAUDE.md`: ссылка на корневые правила, локальные команды, scope каталога, исключения логов.
- **01.11** Дополнить корневой `.gitignore` для build artifacts, пользовательских данных и секретов; проверить `git status` после сборки.

## Проверки

- Сборка Debug и Release фактической схемы; `swift format lint` без замечаний; без предупреждений компилятора.
- Unit test core identifiers / state и UI smoke запуска окна.
- Чистая проверка dependency resolution по pinned versions.
- Запуск приложения из Finder без IDE; первоначальная shell-диагностика без секретов.

## Выходные материалы

- `app/` с воспроизводимым Xcode-проектом, dependency lock, test targets и конфигурацией форматтера
- `app/docs/BUILD.md` и инструкции агентов в `app/`
- ADR-004 и обновлённые `STATUS.md` / `ARCHITECTURE.md`
- `validation/01-foundation.md` и handoff

## Критерии завершения

- [ ] Новая сессия может собрать, проверить линтером и протестировать приложение по сохранённой инструкции.
- [ ] Tests запускаются и имеют фактический результат.
- [ ] Домен не зависит от UI, runtime ownership совместим с ADR-002.
- [ ] Нет реальных пользовательских данных / токенов в репозитории; `git status` после сборки чистый.

Связанные критерии: A01 (первичная сборка).

## Не входит в фазу

- Функциональная terminal runtime реализация следующей фазы.
- Подпись для распространения, updater, сервер или мобильный target.
