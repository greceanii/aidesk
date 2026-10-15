# Phase 05 handoff — SQLite, saved sessions and bounded terminal history

Updated: 2026-10-15
Status: IN_PROGRESS
Phase file: [phases/05-persistence-history.md](../phases/05-persistence-history.md)
Phase start commit: ee8a948 (branch `phase-05`, created from `main` = `origin/main` ee8a948, the merge of PR #6 with phase 04)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 05.1 | TODO | | Versioned migrations, indexes |
| 05.2 | TODO | | Store, serialization, short transactions, one writer, backup |
| 05.3 | TODO | | Project / session / workspace / run / preferences, providerSessionRef, selected session, panel sizes |
| 05.4 | TODO | | SessionEvent log: runtime and phase 04 events |
| 05.5 | TODO | | Transcript segments, bounded scrollback, quotas |
| 05.6 | TODO | | Checkpoint / replay by engine capabilities, version guard, fallback |
| 05.7 | TODO | | Read-only history, separate from a live Run, provider resume, reattach |
| 05.8 | TODO | | Restore metadata without starting CLIs; lost runs interrupted / unknown |
| 05.9 | TODO | | UTC and the clock abstraction |
| 05.10 | TODO | | Missing segment, write denied, orphan tail; errors shown |
| 05.11 | TODO | | Metadata search, 1000 sessions, archives in parts |
| 05.12 | TODO | | Import of `projects.json` (ADR-009) |
| 05.13 | TODO | | Checks: lint, core / store / unit tests, Debug / Release, UI tests (user's Automation Mode approval) |
| 05.14 | TODO | | perf-smoke row against 13008d7; launch with 1000 sessions; memory with a large recording |
| 05.15 | TODO | | Manual checks with the user: Finder restart with the user's projects, saved history, resume of Claude and Codex |
| 05.16 | TODO | | ADR-004 extended, DATA-MODEL, ARCHITECTURE, CLI-INTEGRATION, UX, BUILD, report, STATUS, ACCEPTANCE |

## Environment

- Dirty files / changes by other authors: none (clean working tree at ee8a948).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code and Codex CLI versions are recorded in the report when the real checks run.

## Implemented

(filled in as the steps land)

## Not implemented

(filled in at the end)

## Decisions

- The user's answer (2026-10-15): after `/clear` in Claude Code, `claude --resume` gets the **newest** session ID Claude reported through its hooks (as Codex already follows `/new`); the earlier IDs stay in the event log; without hooks the reference stays the launch's `--session-id`, labelled as such.
- The user's constraints for this phase (2026-10-15): the user's real data in `~/Library/Application Support/dev.aidesk.AIDesk/` is never touched by tests; the import of `projects.json` on real data happens only when the user launches the app (manual check, told in advance which file is renamed and where it goes); recordings stay local, user-only permissions, no raw stdin, no full environment; the archive format and default quotas are proposed in ADR-004, the final retention is decided with the user in phase 11; a restart never starts a CLI by itself; history (read-only), provider resume and a live run are distinguishable; new UI uses DesignTokens and the Islands components.

## Checks

(filled in as the checks run)

## Running and manual checks

(filled in before the manual checks)

## Next actions

Continue from the first step that is not DONE.

## Completion criteria

- [ ] After a restart the list / context / available history are restored.
- [ ] History and resume are distinguishable in the interface.
- [ ] The archive does not grow in RAM without a limit; loss of a recording is not hidden.
- [ ] Migrations and failures are checked; the dogfooding criteria are described in the handoff.
- [ ] The phase 03 project list is imported into SQLite without loss (05.12).
