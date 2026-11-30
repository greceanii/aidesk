# Phase 25 — Windows: projects, tabs and restore

Effort: 6–9 days. Status — `../STATUS.md`. General workflow — `../START-HERE.md`.

## Goal

The Windows app becomes the working shell of the Mac app: the project column, the tabs of a project in one row, the sessions popup, the split, and everything kept between launches — projects, sessions, the layout — and restored after a restart without starting anything, with the provider's own resume for Claude Code and Codex. This phase does for Windows what phases 03, 05 (without the terminal recordings) and the restore part of 10 did for the Mac.

## Dependencies

Hard: 24 (the window, the session runtime, the launch profile).

Decided earlier, not asked again: the Mac's model and database schema where the platform allows (ADR-014); SQLite through `Microsoft.Data.Sqlite` with the Mac's migrations in GRDB's `grdb_migrations` table, a database written by a newer app refused (ADR-004, phase 23); the app owns its processes, Quit warns, after a crash only the provider's resume (ADR-002 and its Windows counterpart in ADR-014); the Mac's hotkeys and close / archive / stop policy (`UX.md`), with Ctrl in place of Cmd.

## Questions for the user before starting

1. The data folder: `%LOCALAPPDATA%\AIDesk\` (not roaming, so it never syncs between machines through a domain profile). Agreed?
2. The hotkeys: the Mac's set with Ctrl in place of Cmd, except where Windows or the terminal needs the key (Ctrl+C, Ctrl+V and Ctrl+W go to the terminal when it has focus; the app's own copy and paste are Ctrl+Shift+C / V, as in Windows Terminal). The proposed table is written at 25.1 and shown before 25.4.
3. A Claude Code and a Codex resume after a restart need one short paid request per CLI (25.9), each named first and run only after the user's yes. Agreed?

## Inputs

- [ADR-014](../decisions/ADR-014-windows-stack.md), [ADR-002](../decisions/ADR-002-process-ownership.md), [ADR-004](../decisions/ADR-004-sqlite-wrapper.md), [ADR-009](../decisions/ADR-009-project-list-before-sqlite.md)
- [UX.md](../UX.md) (projects, tabs, the popup, the split, hotkeys, the close policy), [DATA-MODEL.md](../DATA-MODEL.md)
- `design/prototype/` (the project column, the tab row, the popup, the split boards)
- `handoffs/24-windows-foundation.md`, `validation/23-windows-feasibility.md` (the store measurement)
- The Mac phases this one repeats: [03](03-projects-tabs.md), [05](05-persistence-history.md), [10](10-recovery.md)

## Steps

- **25.1** The hotkey and close-policy table for Windows from `UX.md` (question 2), with each conflict with the terminal or Windows named; shown to the user before the keys are built.
- **25.2** The store: the data folder (question 1), the database with the Mac's migrations up to the newest one the Windows app needs, one ordered writer off the UI thread, WAL, a file of a newer app refused with a clear message, a backup before a migration, private permissions (the folder's ACL for the current user). One AIDesk per data folder: an exclusive lock taken before the store opens, released by the kernel with the process; a second copy says so, brings the first to the front and exits.
- **25.3** Projects: add a folder (the folder picker and a drop), rename, pin, groups, remove from the list (never from disk), the order kept; the project column as on the Mac's board, the active project's environment and branch in the top bar from `.git/HEAD` (no Git command yet).
- **25.4** Tabs: a project's sessions as tabs in one row (pill tabs, scroll arrows, "All N"), new session by provider (shell, Claude Code, Codex), close / archive / stop by the policy of 25.1, reorder by drag, a manual name, the CLI's title as a suggestion; the active session and the split remembered per project.
- **25.5** The sessions popup (Ctrl+K): every session across projects, lazy, search by title, project and session ID, the All / Open / History filters, exact times, the keyboard.
- **25.6** The split: two independent sessions side by side as two islands, each with its own view; one renderer per shown session only.
- **25.7** Restore after a restart: projects, sessions, tabs, the active session, the split and the window's size and place come back with no run started; a run that was live at the end shows as interrupted; Resume starts the provider's own resume (`claude --resume <id>` with the session ID the app gave at launch, `codex resume <id>` with the ID from the session's events or its hooks once phase 26 adds them) or a new run for a shell, in the session's own folder.
- **25.8** Quit and crash: Quit with live sessions warns and ends the trees through their jobs; after a crash (the app killed) the kernel ends the trees, and the next start shows the interrupted runs; nothing is reattached.
- **25.9** The real CLIs on the Surface in a fixture folder: a Claude Code and a Codex session, the app quit and started again, both resumed with their conversation (question 3); the global CLI files' SHA-256 before and after.
- **25.10** Scale: 1000 saved sessions and 30 live ones (the Mac's P-A and P-B) — the start, the popup's search p95, the near and far tab switch p95, memory and idle CPU; the Windows perf-smoke row.

## Checks

- Unit tests of the store (migrations up and refused, the writer's order, the lock), the project and session models and the restore on the Mac and in the workflow.
- The user's look on the Surface against the prototype boards, both themes; the hotkeys of 25.1.
- Restore: a quit, a restart and a killed app each come back with the right projects, tabs, split and interrupted runs, and start nothing by themselves.
- A second copy refused while the first runs.
- The real CLI resume of 25.9; the global CLI files unchanged.
- The scale of 25.10 within `PERFORMANCE.md`'s budgets (start with 1000 saved sessions ≤ 500 ms; near switch p95 ≤ 100 ms, far ≤ 150 ms; idle ≤ 0.2 %; 30 live in the app ≤ 150 MB); Windows perf-smoke compared with phase 24's row, a regression of more than 20 % analysed before DONE.
- `python3 validation/validate_bundle.py` passes.

## Outputs

- `windows/`: the store, projects, tabs, the popup, the split, restore
- `validation/25-windows-projects-tabs.md`; a Windows row of `validation/perf-smoke.md`
- `UX.md` (the Windows hotkey table), `DATA-MODEL.md` (the Windows store's place and differences), the Windows section of `ARCHITECTURE.md`
- `handoffs/25-windows-projects-tabs.md`

## Completion criteria

- [ ] Projects, tabs, the popup and the split work as on the Mac's boards; confirmed by the user on the Surface.
- [ ] Everything of 25.7 comes back after a quit, a restart and a killed app, with no run started; Resume works for both CLIs.
- [ ] One AIDesk per data folder.
- [ ] The scale numbers of 25.10 are within the budgets and Windows perf-smoke has its row.

## Out of scope

- Hooks, statuses, Attention, notifications (phase 26).
- Terminal recordings and the read-only history of an ended run, the Timeline, notes (a later Windows phase).
- Files, Git status and diff, worktrees, the editor (later Windows phases).
- Importing or sharing the Mac app's database: the two apps do not share a file or sync (ADR-014).
