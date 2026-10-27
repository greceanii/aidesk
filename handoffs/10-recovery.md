# Phase 10 handoff — recovery, failures and app lifecycle

Updated: 2026-10-27
Status: IN_PROGRESS
Phase file: [phases/10-recovery.md](../phases/10-recovery.md)
Phase start commit: 24c3b6b (branch `phase-10`, created from `main` fast-forwarded to `origin/main` 24c3b6b — the merge of PR #14 with phase 15)
Last commit: see `git log`
Actual effort: sessions — 2, days — 2 (the second session, 2026-10-27, on branch `phase-10-close` from `main` at 62f4f10, after PR #15)

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 10.1 | DONE | 58c0927 | ADR-002 phase 10 record (base mode, one AIDesk per data directory), ADR-013 (save as you type, drafts), PRODUCT, RISKS Q34 / Q10 / Q44 (accepted) |
| 10.2 | DONE | 91925d6, 264d62d, 1cb3c75 | Q34 closed by T02–T04 (report). Quit / window close: the phase 02 / 05 UI tests (`LaunchSmokeTests`, `PersistenceUITests`) and `FilesUITests` (Quit asks nothing once written) PASS in M1; M3 (a second copy beside Release) confirmed by the user |
| 10.3 | IN_PROGRESS | 91925d6, d7cf89c, 264d62d, 4503b92, 1cb3c75 | T05 PASS (fixtures, whole processes); T20 PASS after a test fix (Codex orphans recorded, accepted: RISKS Q22). Left: manual M7 (a macOS restart) |
| 10.4 | SKIPPED | ADR-002 | Base mode chosen by the user (2026-10-13, confirmed 2026-10-22): no helper, no reattach; A30 does not apply |
| 10.5 | DONE | 6fdae5d | T07, T11 |
| 10.6 | DONE | 6fdae5d, 7727ed5 | T08–T11 |
| 10.7 | DONE | 6fdae5d, 87605af, 52d7d1a | T12, T13 PASS; the UI test `testAConflictLeftAtACrashComesBackAsADraft` PASS in M1; M5 confirmed by the user |
| 10.8 | DONE | d7cf89c, 52d7d1a | T06, T15, T16 PASS; M6 (sleep / wake with live sessions, 4 min asleep) confirmed by the user |
| 10.9 | DONE | 12581cf | Help → Export Diagnostics…; `DiagnosticReportTests`, `DiagnosticsExportTests` (fixture secrets) PASS |
| 10.10 | IN_PROGRESS | 264d62d | T18 typing PASS (no load at idle, +0.1–0.7% while typing, no tree / Git storm). Left: the perf-smoke A/B (T19) — the raw data of the first session was not kept; rerun after M7 on a quiet Mac |
| 10.11 | DONE | 87605af, 4da4528, 264d62d, 52d7d1a | T13, T14 PASS; boards and system published (T22); `FilesUITests` PASS in M1; M4 confirmed by the user |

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

Report: `validation/10-recovery.md` (T01–T23).

## Running and manual checks

Commands from `app/`: `Scripts/check.sh`; `Scripts/test.sh recovery` (whole app copies on temporary data: second copy, kill -9, restart, events after it); `Scripts/perf-typing.sh [--control]`; `Scripts/test.sh cli-kill` (paid, opt-in); `Scripts/test.sh ui` (Automation Mode). Fixture project for M4 / M5: `/private/tmp/aidesk-fixtures/phase-10/autosave-demo` (a Git repository with a Git home of its own beside it; recreated on 2026-10-27 after macOS cleaned `/tmp`, with `README.md` and `src/Billing/Invoice.php`). The manual checks are below.

## Manual checks for the user

Nothing here is marked done without your answer. Your daily AIDesk (pid 40397) runs from `app/build/DerivedData/Build/Products/Release/AIDesk.app`, which the phase rebuilt: quit it (⌘Q) before M2 and start the new build. **No database migration in this phase** (drafts are files, the lock is a file): the new build opens your `metadata.sqlite` as it is, nothing to copy for Q38; an older build still opens it.

- **M1 · UI tests.** `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve Automation Mode. Expected: "Executed 36 tests, with 0 failures" (34 before; `FilesUITests` now has two tests × two themes).
- **M2 · The Release app from Finder.** `cd app && Scripts/build.sh Release && open -R build/DerivedData/Build/Products/Release/AIDesk.app`, double-click it. Expected: your projects and sessions as before (histories, nothing started); Help → Export Diagnostics… saves a text file with versions and counters only (look at it: no names, no paths).
- **M3 · A second copy.** With the Release app from M2 running, double-click `app/build/DerivedData/Build/Products/Debug/AIDesk.app` in Finder (`open -R build/DerivedData/Build/Products/Debug/AIDesk.app`). Expected: the alert "AIDesk is already running", Switch to AIDesk brings the Release window to the front, the Debug copy quits; the Release copy's sessions keep running and nothing in it is marked interrupted.
- **M4 · Save as you type and an agent's change** (fixture copy, not a real project): in AIDesk add the project `/private/tmp/aidesk-fixtures/phase-10/autosave-demo`, open `src/Billing/Invoice.php` from the tree — it is editable at once, no Edit. Type a comment, stop typing: within ~1.5 s the status line says "Saved hh:mm:ss" (`cat /private/tmp/aidesk-fixtures/phase-10/autosave-demo/src/Billing/Invoice.php` in a terminal shows it). Then type again and, within a second, in a Shell session of that project run `printf '// agent\n' >> src/Billing/Invoice.php`. Expected: the banner "The file changed on disk", the status "Not saved — the file changed on disk", the file keeps the agent's line and no autosave writes over it; Reload from Disk or Overwrite decides. The Changes tab shows the file changed, the tree does not flicker.
- **M5 · A draft after a forced quit.** In the same project make the conflict of M4 again (do not choose), then Force Quit AIDesk (⌥⌘⎋ → AIDesk → Force Quit; your other live sessions end with it — do it when none matters). Start AIDesk from Finder again. Expected: the file reopens with "Unsaved changes recovered · the file changed since"; Restore Changes keeps your text as a conflict to resolve — the conflict banner, your text in the editor, the agent's in the file; Discard shows the file as it is. Overwrite or Reload from Disk.
- **M6 · Sleep and wake.** With a Shell session running `while true; do date; sleep 5; done` and an idle Claude Code session, put the Mac to sleep (Apple menu → Sleep) for at least a minute, then wake it. Expected: both sessions alive (the dates continue, Claude answers), no session shown interrupted, an open file still in sync.
- **M7 · A macOS restart.** With live sessions, restart macOS: AIDesk asks "N sessions are still running" — Stop and Quit lets the restart go on (Cancel stops it). After the restart open AIDesk: the sessions come back as histories, nothing starts, Resume is offered for the agents.

Results of 2026-10-27 (`validation/10-recovery.md`, "Manual checks"): M1–M6 PASS; T20 run with the user's go (2026-10-23), PASS after a test fix. **M7 is agreed by the user, at a moment they choose.**

## Next actions

Checkpoint 2026-10-27 (commit after 52d7d1a, branch `phase-10-close`, nothing pushed): M1–M6 and T20 done and recorded. The session runs in iTerm2; M7 restarts macOS and ends it — continue in a new session (`claude --resume` in `/Users/macbook/Sites/aidesk`) from step 1.

1. **M7** (the user restarts at a moment they choose): with live sessions in the Release AIDesk, Apple menu → Restart; AIDesk asks "N sessions are still running", Stop and Quit lets the restart go on. After the restart open AIDesk from Finder: histories, nothing started, Resume offered for the agents. Traces: the unified log has a day only — the next session reads `log show --predicate 'subsystem == "dev.aidesk.AIDesk"' --last 1h` (`/usr/bin/log`, not the zsh builtin) for `Quit: stopping N live runs` before the restart and the launch after it; `lsof` on `AIDesk.lock`; no `drafts/`.
2. **T19, the perf-smoke A/B** right after the restart, the Mac quiet (on 2026-10-27 the load was 56: a Docker VM, PhpStorm, Chrome — the user chose to measure after the restart): interleaved current / base 24c3b6b (worktree at the session's scratchpad `ab-24c3b6b`, its Release built; recreate it with `git worktree add` if the scratchpad was cleaned), A B A B, profile v2, the window visible; record the current row with `Scripts/perf-smoke.sh --phase 10 --record --note "..."`; the report's T19 section.
3. `ACCEPTANCE.md` (A10, A11, A13, A24, A25 with evidence; A30 not applicable), STATUS (phase 10 DONE, next 11), `Scripts/check.sh`, a self-review of `git diff 62f4f10..HEAD`, the final commit. No push: the user pushes and opens the PR.

## Completion criteria

- [ ] Every lifecycle scenario has a verified expected result.
- [ ] History / metadata / drafts are restored within the accepted policy; resume is available after a crash.
- [ ] Live reattach is not promised in the base mode.
- [ ] Write failures are not masked; new runtime costs are measured.
