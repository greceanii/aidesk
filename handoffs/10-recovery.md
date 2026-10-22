# Phase 10 handoff — recovery, failures and app lifecycle

Updated: 2026-10-22
Status: IN_PROGRESS
Phase file: [phases/10-recovery.md](../phases/10-recovery.md)
Phase start commit: 24c3b6b (branch `phase-10`, created from `main` fast-forwarded to `origin/main` 24c3b6b — the merge of PR #14 with phase 15)
Last commit: see `git log`
Actual effort: sessions — 1, days — 1

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 10.1 | DONE | 58c0927 | ADR-002 phase 10 record (base mode, one AIDesk per data directory), ADR-013 (save as you type, drafts), PRODUCT, RISKS Q34 / Q10 / Q44 (accepted) |
| 10.2 | IN_PROGRESS | 91925d6 | Q34 done: `DataDirectoryLock` (flock, kernel-released), `AlreadyRunning`, `Scripts/test.sh recovery` second-copy PASS (mutation without the lock FAILS). Left: Quit cancel / confirm and window close re-checked in the UI tests run; the manual second Release copy from Finder beside Debug |
| 10.3 | IN_PROGRESS | 91925d6, d7cf89c | `recovery` kill-ui-children / kill-ui-restart PASS (fixtures). Left: real CLIs kill UI → restart → resume (paid, one short request per provider — ask the user first) |
| 10.4 | SKIPPED | ADR-002 | Base mode chosen by the user (2026-10-13, confirmed 2026-10-22): no helper, no reattach; A30 does not apply |
| 10.5 | IN_PROGRESS | 6fdae5d | Torn / cut WAL tail on crash copies PASS; interrupted migration = phase 05 `aFailedMigrationRollsBackAsAWhole`; segment tail = `reconciliationRepairsTheTailOfARunTheAppLost`. Left: list them in the report |
| 10.6 | IN_PROGRESS | 6fdae5d, 7727ed5 | Disk full on hdiutil images (core: save, draft, recording, SQLite; app: `DiskFullTests`) PASS; denied writes PASS. Left: missing archive referenced (phase 05 test), report |
| 10.7 | IN_PROGRESS | 6fdae5d, 87605af | `DraftStore`, restore banner, `AutosaveTests.aDraftComesBackAfterACrash…` PASS; UI test `testAConflictLeftAtACrashComesBackAsADraft` written, not run (Automation Mode). Left: UI run, manual check, cost measurement |
| 10.8 | IN_PROGRESS | d7cf89c | Wake handler + `WakeTests` PASS; `recovery` events-after-restart PASS; clock / zone / CLI crash / folder gone = earlier tests (list in report). Left: manual sleep / wake and macOS restart |
| 10.9 | DONE | 12581cf | Help → Export Diagnostics…; `DiagnosticReportTests`, `DiagnosticsExportTests` (fixture secrets) PASS |
| 10.10 | TODO | | perf-smoke + a typing measurement (CPU, disk writes a minute, Git / tree updates) |
| 10.11 | IN_PROGRESS | 87605af | Implemented; `AutosaveTests` 8 PASS (mutation of the own-write filter FAILS); `FilesUITests` rewritten, not run. Left: design boards + publish (ADR-012), UX / DATA-MODEL / ARCHITECTURE / BUILD docs, UI tests by the user, manual check |

## Environment

- Dirty files / changes by other authors: none (clean tree at 24c3b6b).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); the CLIs are recorded when the real resume check runs.

## Decisions

The user's decisions at the start of the phase (2026-10-22), not to be asked again:

- **Lifecycle:** the base mode of ADR-002 — the app owns the processes; after a crash, history and the provider's resume. No runtime / helper and no reattach: 10.4 is not done, A30 does not apply. Live reattach is promised nowhere, in the UI or the documents.
- **Editor drafts are restored (10.7).** With save as you type they cover what could not be written: a conflict, a write error, the last seconds before a crash. Unsaved text is written periodically and atomically into AIDesk's data, never into the file itself, readable by the user only. After a crash or a restart the file opens with its draft and a choice "Restore Changes / Discard". When the file changed outside meanwhile it is a conflict: neither the buffer nor the file is lost. A draft is deleted after Save or Discard. The cost of the draft writes is measured (CPU, disk writes).
- **Save as you type, as in PhpStorm** — a change of scope: step 10.11. A file opens editable at once; "Read-only → Edit → Done" goes. Read-only stay only the limited files of phase 06 (binary, above 10 MB, not UTF, unreadable). Autosave: after a pause in typing of 1–2 s (1.5 s by default), when the focus leaves (the terminal, another tab, another app), when a file is switched or closed, when the window closes and at Quit. Settings → Editor: on by default, the delay adjustable; ⌘S saves at once. Every autosave goes through the atomic save of phase 06 with its check of the disk: a file the agent changed is not written — the banner "The file changed on disk", autosave of that file paused until the user chooses; an agent's edit is never overwritten silently. Encoding, line endings and permissions kept; no format on save; a buffer equal to the disk writes nothing; two saves run one after the other. A write error (no permission, disk full) is a banner without a retry loop; the text stays in the buffer and in the draft. ⌘Z works across autosaves while the file is open; "Revert to Opened Version" with a confirmation goes back to the text at opening. Closing a file, the window and Quit ask nothing when everything is saved; they ask only about buffers that could not be written (a conflict or an error). The status line says "Saving…", "Saved 12:04:05" and "Not saved — <reason>". The app's own writes do not reload its buffer and cause no storm of tree or Git status updates. Accepted risk: an agent may read a file in the middle of the user's typing (RISKS). The UI tests that rely on "read-only first", Edit, Save and Done are updated on purpose and listed here. The editor's boards and, where needed, the design system are updated and published again (ADR-012). perf-smoke measures continuous typing apart: CPU, disk writes a minute, Git and tree updates.
- **A second copy on the same data — refuse and switch (RISKS Q34).** A lock of the data directory that the kernel releases when the process dies (`flock` on a lock file). The second copy shows "AIDesk is already running", brings the first to the front and quits. Before it quits it writes nothing: no migrations, no import, no hook socket, no interrupted marks. Tests and UI tests with their own data directories do not get in each other's way. Q34 is closed with tests.
- **New UI** (the recovery banner, the draft, the second copy, disk full, write denied, archive missing, the diagnostics export) only on the phase 15 design system; new tokens or components go into `design/system`, new states as boards into `design/prototype`; both artifacts published again by ADR-012 (compare first, never force). No other publications.
- **Failure injection only in fixtures:** "disk full" on a small disk image (`hdiutil`) in a temporary folder, never the real disk; "write denied" and "path unavailable" on fixture folders; kill UI only for a copy of the app with its own data directory, never the user's running AIDesk; an interrupted migration, a damaged tail and a checkpoint on copies of a fixture database. The user's data in `~/Library/Application Support/dev.aidesk.AIDesk/` is never touched by tests. A database migration, if any, is announced with what to copy before the first launch of the new build (Q38).
- **Diagnostics export (10.9):** versions and metrics, without terminal history, environment, paths with secrets and tokens; a test on fixture data checks it.
- **Real CLIs:** kill UI → restart → resume Claude Code and Codex in the original cwd in a fixture folder, through `cli-resume` or its extension; paid: at most one short request per provider, and the user is told before.
- **Manual checks** (sleep / wake with live sessions, a macOS restart, a second Release copy from Finder beside Debug, draft recovery after a forced quit, save as you type and a conflict with an agent on a fixture copy of a project, the Automation Mode approval for UI tests, the `.app` from Finder) are never marked done without the user's confirmation; the session stops and gives exact instructions.
- **perf-smoke** on the same main screen as the last phase 15 row, compared by profile and the threshold of `PERFORMANCE.md`; a busy Mac — an interleaved A/B. New background work (draft autosave, the lock) must give no constant load.
- `ACCEPTANCE.md` A10, A11, A13, A24, A25 only by actual checks with links to `validation/`; A30 not applicable (ADR-002).

## Implemented

See the step table. Unit 260+ and core tests green at 87605af (full unit run); later commits ran their own suites. UI tests changed on purpose: `FilesUITests` (read-only first / Edit / Save / Done → editable, autosave, conflict, Quit without a question; new draft-after-crash test). Unit tests changed on purpose: `FilesTests` (autosave off for the explicit-save tests, `isEditable` / `readOnlyReason`), `GitWorkspaceTests.dirtyBuffersStayWithTheirWorkspace`, `SnapshotTests` (Settings with Editor).

## Not implemented

10.10, the design boards and their publication, the documents, the validation report, perf-smoke, the real-CLI resume after kill, the manual checks, `ACCEPTANCE.md`, the final commit. No database migration in this phase (drafts are files): nothing to copy for Q38.

## Checks

Report: `validation/10-recovery.md` (started with the first check).

## Running and manual checks

Nothing yet.

## Next actions (checkpoint 2026-10-22, session stopped at the usage limit)

1. Full `Scripts/check.sh` on 7727ed5.
2. Design: boards for the editor without Edit / Done (status "Saving… / Saved / Not saved — …"), the recovered-draft banner, the second-copy alert, disk full / write denied / archive missing, the diagnostics export, Settings → Editor; publish both artifacts by ADR-012 (compare first, no force).
3. Docs: `UX.md` (Files), `DATA-MODEL.md` (drafts), `ARCHITECTURE.md` (data files: `AIDesk.lock`, `drafts/`), `app/docs/BUILD.md` (`test.sh recovery`, `--already-running-quietly`), `TESTING.md`, a recovery runbook.
4. 10.10: perf-smoke on the phase 15 screen (A/B if busy) and a typing measurement.
5. Tell the user, then the paid real-CLI kill → restart → resume (one short request per provider).
6. Stop for the user's manual checks: UI tests (Automation Mode), sleep / wake, macOS restart, second Release copy beside Debug, draft after a forced quit, autosave + agent conflict on a fixture copy, `.app` from Finder.
7. `validation/10-recovery.md`, `ACCEPTANCE.md` (A10, A11, A13, A24, A25; A30 not applicable), STATUS, final commit.

## Completion criteria

- [ ] Every lifecycle scenario has a verified expected result.
- [ ] History / metadata / drafts are restored within the accepted policy; resume is available after a crash.
- [ ] Live reattach is not promised in the base mode.
- [ ] Write failures are not masked; new runtime costs are measured.
