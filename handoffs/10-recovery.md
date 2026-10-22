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
| 10.1 | TODO | | ADR-002 base mode; the user's decisions of 2026-10-22 recorded (PRODUCT, ADR-002, ADR-013) |
| 10.2 | TODO | | Window close / Quit / stop; with it RISKS Q34: one AIDesk per data directory |
| 10.3 | TODO | | Kill UI / OS restart: interrupted runs, provider resume |
| 10.4 | SKIPPED | ADR-002 | Base mode chosen by the user (2026-10-13, confirmed 2026-10-22): no helper, no reattach; A30 does not apply |
| 10.5 | TODO | | Migrations, segments, WAL checkpoint, tails after a crash |
| 10.6 | TODO | | Disk full, write denied, archive missing; bounded queues |
| 10.7 | TODO | | Editor drafts restored after a crash (user decision 2026-10-22) |
| 10.8 | TODO | | Sleep / wake, clock / zone, CLI crash, project / worktree moved, the event transport after a restart |
| 10.9 | TODO | | Diagnostics export without history, environment, secret paths or tokens |
| 10.10 | TODO | | New background work measured (drafts, autosave, the lock); no helper, no new archive format |
| 10.11 | TODO | | Save as you type, as in PhpStorm (scope change by the user, 2026-10-22) |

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

Nothing yet.

## Not implemented

Everything (the phase has just started).

## Checks

Report: `validation/10-recovery.md` (started with the first check).

## Running and manual checks

Nothing yet.

## Next actions

10.1: record the decisions (PRODUCT, ADR-002, ADR-013), then 10.2 with the single-instance lock.

## Completion criteria

- [ ] Every lifecycle scenario has a verified expected result.
- [ ] History / metadata / drafts are restored within the accepted policy; resume is available after a crash.
- [ ] Live reattach is not promised in the base mode.
- [ ] Write failures are not masked; new runtime costs are measured.
