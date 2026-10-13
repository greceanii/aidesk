# Источники для реализации

Подборка подготовлена 2026-10-09. Документация библиотек и CLI изменяется: при запуске фазы проверять её вместе с фактической установленной версией. Источник из интернета не подтверждает совместимость на целевом Mac.

## Нативный интерфейс и тесты

- [NSViewRepresentable — Apple](https://developer.apple.com/documentation/swiftui/nsviewrepresentable): мост для AppKit view в SwiftUI.
- [Testing — Apple](https://developer.apple.com/documentation/xcode/testing): Swift Testing, XCTest и UI-автоматизация.
- [Writing and running performance tests — Apple](https://developer.apple.com/documentation/xcode/writing-and-running-performance-tests): измерения в тестах.
- [NSTextView — Apple](https://developer.apple.com/documentation/appkit/nstextview): справочник выбранного редакторного компонента; детали проверить в фазе 05.

## Терминальный движок

- [SwiftTerm — официальный репозиторий](https://github.com/migueldeicaza/SwiftTerm): embedding в macOS, TerminalView и LocalProcessTerminalView, testing, Unicode и terminal recording.
- [SwiftTerm releases](https://github.com/migueldeicaza/SwiftTerm/releases): выбрать совместимую версию, не полагаться на moving main.
- [Ghostty — официальный репозиторий](https://github.com/ghostty-org/ghostty): libghostty как кандидат встраиваемого движка. API/build/integration cost проверяются spike, производительность сравнивается одинаковыми fixtures.

## CLI и события

- [Claude Code hooks reference](https://code.claude.com/docs/en/hooks): официальные события и их семантика. Stop/Notification нельзя без проверки считать универсальными task-completed/permission-required: нужен конкретный subtype и текущая версия.
- [Codex developer commands / CLI reference](https://learn.chatgpt.com/docs/developer-commands?surface=cli): запуск, доступные команды и режимы.
- [Codex hooks](https://learn.chatgpt.com/docs/hooks): проверить доступность в установленной версии и совместимость с интерактивным TUI.
- [Codex — официальный репозиторий](https://github.com/openai/codex): актуальная реализация и releases при необходимости уточнения контрактов.

Не копировать целиком чужие документы в этот комплект; хранить ссылки и собственные проверенные capability matrix. Приватные внутренние форматы provider transcript не считать API.

## Git и SQLite

- [git-worktree](https://git-scm.com/docs/git-worktree): создание, подключение и machine-readable list.
- [git-status](https://git-scm.com/docs/git-status): справочник форматов; конкретный parser проверить fixtures фазы 06.
- [git-diff](https://git-scm.com/docs/git-diff): staged/unstaged, paths и ограничения diff.
- [SQLite WAL](https://sqlite.org/wal.html): concurrency и checkpoint; WAL не означает несколько одновременных writers.
- [SQLite backup API](https://sqlite.org/backup.html): ориентир согласованного backup, реализацию выбрать по wrapper.

## Рассмотренные альтернативы оболочки

- [Tauri architecture](https://v2.tauri.app/concept/architecture/).
- [Electron introduction](https://www.electronjs.org/docs/latest/).

Они сохранены для объяснения выбора. Разработка в этом плане нативная; пересмотр стека — отдельный ADR, а не побочная оптимизация.
