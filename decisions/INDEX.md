# Архитектурные решения

| ID | Тема | Текущий статус | Когда решить |
|---|---|---|---|
| ADR-001 | Native Swift + SwiftUI/AppKit, desktop macOS | Рабочее направление пользователя; Xcode 26.3 / Swift 6.2.4 на целевом Mac | 00–01 |
| ADR-002 | Ownership PTY и продолжение после Quit / UI crash | OPEN. Предложенный дефолт: приложение владеет процессами, после сбоя — история и provider resume (`claude --session-id` / `--resume`, `codex resume`); durable runtime — только по подтверждённому требованию. Требует ответа пользователя | 00 |
| ADR-003 | SwiftTerm / libghostty и pinned version | OPEN. Критерии: совместимость с Claude/Codex TUI, клавиатура (Shift+Enter, Option как Meta), доступ приложения к OSC 0/2/7/9/133/777 и BEL, стоимость headless state. libghostty имеет рабочий пример встраивания в Swift/AppKit (cmux) | 00 |
| ADR-004 | SQLite wrapper, миграции, archive format / retention | OPEN | 01, 05 |
| ADR-005 | Источники событий Claude / Codex, привязка к сессии, trusted transport | OPEN. Кандидаты: hooks на одну сессию через `claude --settings` / `codex -c`, env `AIDESK_SESSION_ID` / `AIDESK_RUN_ID`, терминальные сигналы, локальный unix-socket | 00 исследование, 04 финал |
| ADR-006 | Minimum macOS, архитектуры CPU, distribution / sandbox | OPEN | 00–01, 12 |
| [ADR-007](ADR-007-single-repository.md) | Единый Git-репозиторий для плана и кода | ACCEPTED 2026-10-13 | — |
| [ADR-008](ADR-008-build-vs-adopt.md) | Своё приложение / форк open-source продукта / готовый продукт | ACCEPTED 2026-10-13: своё приложение; cmux — источник решений, Conductor / Superset не подходят (R09) | — |

Создавать отдельный ADR по `TEMPLATE.md`, если решение принято. Не считать строку этого реестра готовым ADR с доказательствами.
