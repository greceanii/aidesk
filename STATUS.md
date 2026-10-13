# Состояние разработки

Обновлено: 2026-10-13. **Фаза 00 — DONE (условный GO). Next phase: 13-english-translation (user decision: before 01), then 01-foundation.**

## Пути и среда

- Репозиторий: `/Users/macbook/Sites/aidesk` (локальный Git, ветка `main`, без remote). План в корне, код — `app/` (ещё не создан), spike фазы 00 — `experiments/phase-00/`.
- Целевой Mac (подтверждено фазой 00): Apple M2 Pro, 12 ядер, 32 ГБ RAM, macOS 15.7.4 (24G517), shell zsh.
- Xcode 26.3 (17C529), Apple Swift 6.2.4, MacOSX SDK 26.2, `swift format` 6.2.3. Схема сборки — фаза 01.
- Claude Code 2.1.296: `~/.local/bin/claude` (виден только после `.zshrc`). Codex CLI 0.162.1: `/opt/homebrew/bin/codex` (после `.zprofile`). Из Finder PATH `/usr/bin:/bin:/usr/sbin:/sbin`, без LANG — launch profile обязателен (Q08, `CLI-INTEGRATION.md`).
- tmux не установлен.
- Минимальная macOS: 15.0, только arm64, без App Sandbox — предварительно (ADR-006), подтвердить в 01.
- Терминальный движок: SwiftTerm 1.99.0, exact, commit `2dad6a1` (ADR-003). Обязательны нормализация Ctrl+буква при нелатинской раскладке и drop файлов силами приложения.
- Схема приложения / команды build и test: TBD в фазе 01 (`app/docs/BUILD.md`).
- Политика процессов при Quit: приложение владеет процессами и деревом потомков, Quit предупреждает, после сбоя — provider resume (ADR-002, accepted).
- Своё приложение / форк / готовый продукт: своё приложение (ADR-008, accepted). Источники событий агентов — ADR-005 (proposed, финал в 04).

## Фазы

Начинать фазу можно, когда все её **жёсткие зависимости** DONE. Рекомендованный порядок: 00 → 13 → 01 → 02 → 03 → 04 → 05 → 06 → 07 → 08 → 09 → 10 → 11 → 12. Отклонение от порядка записывается ниже в «Последних результатах».

| ID | Фаза | Жёсткие зависимости | Статус | Отчёт / коммит | Факт. сессии / дни |
|---|---|---|---|---|---|
| 00 | [Среда, терминал, CLI, готовые продукты](phases/00-feasibility.md) | — | DONE (условный GO) | [handoff](handoffs/00-feasibility.md), [протокол](validation/00-feasibility.md) | 1 / 1 |
| 13 | [Translate the project to English](phases/13-english-translation.md) | — | IN_PROGRESS | [handoff](handoffs/13-english-translation.md) | 1 / 1 |
| 01 | [Структура приложения и сборка](phases/01-foundation.md) | 00 (GO) | TODO | — | — |
| 02 | [PTY, процессы, perf-smoke](phases/02-terminal-runtime.md) | 01 | TODO | — | — |
| 03 | [Проекты, вкладки, popup, split](phases/03-projects-tabs.md) | 02 | TODO | — | — |
| 04 | [Внимание: статусы агентов и уведомления](phases/04-attention.md) | 03 | TODO | — | — |
| 05 | [Хранение сессий и истории](phases/05-persistence-history.md) | 03 | TODO | — | — |
| 06 | [Дерево, поиск файлов, редактор](phases/06-files-editor.md) | 03 | TODO | — | — |
| 07 | [Git, worktree, diff](phases/07-git-worktrees.md) | 06 | TODO | — | — |
| 08 | [Хронология задач, даты, resume](phases/08-timeline-history.md) | 04, 05 | TODO | — | — |
| 09 | [Масштаб и производительность](phases/09-performance.md) | 05, 06, 07, 08 | TODO | — | — |
| 10 | [Восстановление и жизненный цикл](phases/10-recovery.md) | 05, 08 | TODO | — | — |
| 11 | [Приёмка и личная beta](phases/11-beta-acceptance.md) | 09, 10 | TODO | — | — |
| 12 | [Установка и распространение](phases/12-distribution.md) | 11 | TODO · опционально | — | — |

Статусы: TODO / IN_PROGRESS / BLOCKED / DONE / DEFERRED. DEFERRED требует причины и изменения приёмки; это не DONE.

## Последние результаты

- 2026-10-13, plan change (user request): new phase 13 — translate everything in the project to English, recommended right after 00 and before 01; from now on everything is written in English only (`AGENTS.md`, rule 2).

- 2026-10-13, фаза 00 — **условный GO**. Своё приложение (ADR-008); SwiftTerm 1.99.0 работает с Claude Code 2.1.296 и Codex 0.162.1: перенос строки, вставка изображений, drop путей, сигналы OSC 0/2/7/9/133/7501 и BEL; hooks на один запуск для обоих CLI без изменения глобальных конфигов, две одновременные сессии не смешиваются; Release baseline — пустое окно ≈51 МБ RSS, 1 видимый + 10 скрытых PTY ≈58 МБ RSS, простой ≤0,25% ядра. Условия: нормализация Ctrl при нелатинской раскладке (Codex), завершение дерева потомков (Codex оставляет MCP-серверы), pinned preview-версия SwiftTerm. Отчёт — `handoffs/00-feasibility.md`.

- 2026-10-13: план реструктурирован по ревью — единый Git-репозиторий, единое задание запуска, шаги с ID, граф зависимостей, новая фаза 04 «Внимание», perf-smoke с фазы 02, готовые продукты и возможности CLI в фазе 00. Исходный комплект — первый коммит репозитория.
- Макет вкладок ранее проверен в браузере (`validation/prototype-checks.md`). Это не тесты нативного приложения.
- Никакие критерии реализации приложения не отмечены выполненными.

## Блокировки

Блокировок не обнаружено: Xcode установлен, оба CLI доступны из терминала.
