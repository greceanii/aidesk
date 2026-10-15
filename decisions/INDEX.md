# Architecture decisions

| ID | Topic | Current status | When to decide |
|---|---|---|---|
| ADR-001 | Native Swift + SwiftUI/AppKit, macOS desktop | The user's working direction; Xcode 26.3 / Swift 6.2.4 on the target Mac | 00–01 |
| [ADR-002](ADR-002-process-ownership.md) | PTY ownership and continuation after Quit / UI crash | ACCEPTED 2026-10-13: the app owns the processes and the descendant tree; Quit warns; after a crash — provider resume (`claude --resume <session-id>`, `codex resume <id>`, both verified) | — |
| [ADR-003](ADR-003-terminal-engine.md) | SwiftTerm / libghostty and a pinned version | ACCEPTED 2026-10-13: SwiftTerm 1.99.0 (exact, 2dad6a1), kitty keyboard, `observeOscEvents`; mandatory normalization of Ctrl+letter with a non-Latin keyboard layout; libghostty was not needed | — |
| [ADR-004](ADR-004-sqlite-wrapper.md) | SQLite wrapper, migrations, archive format / retention | ACCEPTED 2026-10-14 (01), extended 2026-10-15 (05): GRDB.swift 7.11.1 exact (b83108d) in the `AIDeskStore` target, migrations v1–v3, `DatabasePool` (WAL) behind one ordered writer, a newer database refused; recordings in files — format v1 (4 MiB segments, LZFSE when closed), recorded through the app's own `LocalProcess` tap; proposed quotas 256 MB per run, 2 GB in total; the resume reference follows the newest session ID (`/clear`) | 11 (final retention) |
| [ADR-005](ADR-005-agent-events.md) | Claude / Codex event sources, binding to a session, trusted transport | ACCEPTED 2026-10-15 (04): per-launch hooks (Claude `--settings '<json>'`, Codex `-c` + trust from `hooks/list`), the bundled `aidesk-hook`, a unix socket per app process (0700 / 0600), a status machine per run, OSC 7501 / 9 / BEL with a reliability label; Claude Code 2.1.300, Codex 0.162.1 | — |
| [ADR-006](ADR-006-platform-distribution.md) | Minimum macOS, CPU architectures, distribution / sandbox | ACCEPTED 2026-10-14 (01): macOS 15.0, arm64 only, no App Sandbox, a local ad-hoc build — confirmed by the app build | 12 (channel, signing) |
| [ADR-007](ADR-007-single-repository.md) | A single Git repository for the plan and the code | ACCEPTED 2026-10-13 | — |
| [ADR-008](ADR-008-build-vs-adopt.md) | Own app / fork of an open-source product / ready-made product | ACCEPTED 2026-10-13: own app; cmux is a source of solutions, Conductor / Superset do not fit (R09) | — |
| [ADR-009](ADR-009-project-list-before-sqlite.md) | The project list before SQLite | ACCEPTED 2026-10-14 (03, user decision): `projects.json` in `~/Library/Application Support/dev.aidesk.AIDesk/`, atomic writes, behind `ProjectStore` (part of `SessionStore`); phase 05 imports it (05.12) | 05 (import) |
| [ADR-010](ADR-010-design-system.md) | Design system and themes | ACCEPTED 2026-10-15 (user decision): JetBrains Islands look in a light and a dark theme, native macOS controls, tokens in one Swift file checked against `DESIGN-SYSTEM.md`, SF Mono in the terminal | 14 (implementation) |

Create a separate ADR from `TEMPLATE.md` once a decision is made. Do not treat a row of this register as a finished ADR with evidence.
