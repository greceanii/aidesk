# Архитектурные решения

| ID | Тема | Текущий статус | Когда решить |
|---|---|---|---|
| ADR-001 | Native Swift + SwiftUI/AppKit, desktop macOS | Рабочее направление пользователя; Xcode 26.3 / Swift 6.2.4 на целевом Mac | 00–01 |
| [ADR-002](ADR-002-process-ownership.md) | Ownership PTY и продолжение после Quit / UI crash | ACCEPTED 2026-10-13: приложение владеет процессами и деревом потомков; Quit предупреждает; после сбоя — provider resume (`claude --resume <session-id>`, `codex resume <id>`, оба проверены) | — |
| [ADR-003](ADR-003-terminal-engine.md) | SwiftTerm / libghostty и pinned version | ACCEPTED 2026-10-13: SwiftTerm 1.99.0 (exact, 2dad6a1), kitty keyboard, `observeOscEvents`; обязательная нормализация Ctrl+буква при нелатинской раскладке; libghostty не понадобился | — |
| ADR-004 | SQLite wrapper, миграции, archive format / retention | OPEN | 01, 05 |
| [ADR-005](ADR-005-agent-events.md) | Источники событий Claude / Codex, привязка к сессии, trusted transport | PROPOSED 2026-10-13 (00): hooks на один запуск (Claude `--settings`, Codex `-c` + доверие через session flags), unix-socket 0600, OSC 7501 / 9 / BEL с меткой надёжности | 04 финал |
| [ADR-006](ADR-006-platform-distribution.md) | Minimum macOS, архитектуры CPU, distribution / sandbox | PROPOSED 2026-10-13 (00): macOS 15.0, arm64, без App Sandbox, локальная ad-hoc сборка | 01, 12 |
| [ADR-007](ADR-007-single-repository.md) | Единый Git-репозиторий для плана и кода | ACCEPTED 2026-10-13 | — |
| [ADR-008](ADR-008-build-vs-adopt.md) | Своё приложение / форк open-source продукта / готовый продукт | ACCEPTED 2026-10-13: своё приложение; cmux — источник решений, Conductor / Superset не подходят (R09) | — |

Создавать отдельный ADR по `TEMPLATE.md`, если решение принято. Не считать строку этого реестра готовым ADR с доказательствами.
