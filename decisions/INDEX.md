# Architecture decisions

| ID | Topic | Current status | When to decide |
|---|---|---|---|
| ADR-001 | Native Swift + SwiftUI/AppKit, macOS desktop | The user's working direction; Xcode 26.3 / Swift 6.2.4 on the target Mac | 00–01 |
| [ADR-002](ADR-002-process-ownership.md) | PTY ownership and continuation after Quit / UI crash | ACCEPTED 2026-10-13: the app owns the processes and the descendant tree; Quit warns; after a crash — provider resume (`claude --resume <session-id>`, `codex resume <id>`, both verified) | — |
| [ADR-003](ADR-003-terminal-engine.md) | SwiftTerm / libghostty and a pinned version | ACCEPTED 2026-10-13: SwiftTerm 1.99.0 (exact, 2dad6a1), kitty keyboard, `observeOscEvents`; mandatory normalization of Ctrl+letter with a non-Latin keyboard layout; libghostty was not needed | — |
| ADR-004 | SQLite wrapper, migrations, archive format / retention | OPEN | 01, 05 |
| [ADR-005](ADR-005-agent-events.md) | Claude / Codex event sources, binding to a session, trusted transport | PROPOSED 2026-10-13 (00): per-launch hooks (Claude `--settings`, Codex `-c` + trust via session flags), unix socket 0600, OSC 7501 / 9 / BEL with a reliability label | 04 final |
| [ADR-006](ADR-006-platform-distribution.md) | Minimum macOS, CPU architectures, distribution / sandbox | PROPOSED 2026-10-13 (00): macOS 15.0, arm64, no App Sandbox, a local ad-hoc build | 01, 12 |
| [ADR-007](ADR-007-single-repository.md) | A single Git repository for the plan and the code | ACCEPTED 2026-10-13 | — |
| [ADR-008](ADR-008-build-vs-adopt.md) | Own app / fork of an open-source product / ready-made product | ACCEPTED 2026-10-13: own app; cmux is a source of solutions, Conductor / Superset do not fit (R09) | — |

Create a separate ADR from `TEMPLATE.md` once a decision is made. Do not treat a row of this register as a finished ADR with evidence.
