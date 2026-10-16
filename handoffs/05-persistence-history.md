# Phase 05 handoff — SQLite, saved sessions and bounded terminal history

Updated: 2026-10-16
Status: DONE
Phase file: [phases/05-persistence-history.md](../phases/05-persistence-history.md)
Phase start commit: ee8a948 (branch `phase-05`, created from `main` = `origin/main` ee8a948, the merge of PR #6 with phase 04)
Closing branch: `phase-05-close` from `main` = `origin/main` 3ac3a09 (the merge of PR #7), not pushed
Last commit: see `git log`
Actual effort: sessions — 3 (the implementation, the PR 7 review fixes, the closing), days — 2

## Phase steps

Source of truth for resuming: the next session continues from the first step that is not DONE. Statuses: TODO / IN_PROGRESS / DONE / BLOCKED / SKIPPED (SKIPPED only with a reason and agreement).

| Step | Status | Commit / evidence | Note |
|---|---|---|---|
| 05.1 | DONE | 6cf999a; `StoreMigrations`, `StoreMigrationTests` | v1-projects, v2-sessions-runs-events, v3-recordings-view; indexes by project, activity, workspace, session+start, (session, sequence) |
| 05.2 | DONE | 6cf999a, 0f24cc2; `SQLiteSessionStore`, `StoreRecords`, `StoreWriter`, `SessionPersistence` | One `DatabasePool` (WAL) behind one ordered queue; batches of 300 ms; online backup; TRUNCATE checkpoint at Quit; newer database refused |
| 05.3 | DONE | 0f24cc2; `PersistenceTests.aRestartRestores…` | Project / workspace / session / run / layout / project views; providerSessionRef; no environment, no input |
| 05.4 | DONE | 0f24cc2, a3f1509; `PersistenceTests.agentEventsAreLogged…` | Runtime events, hook events, status changes, `providerSessionChanged`; sequences continue after a restart |
| 05.5 | DONE | 6cf999a, af79354; `TranscriptRecorder`, `PTYTerminalView`; `TranscriptTests`, `RecordingTests` | Format v1, 4 MiB segments, LZFSE, 256 MB per run, 2 GB in total (setting); a recording run never removed |
| 05.6 | DONE | af79354; `HistoryTerminal`; `RecordingTests.aReplayShows…` | Replay equals the live buffer and screen; no checkpoints (engine has none), version guard, fallback text |
| 05.7 | DONE | d17a22b; `HistoryPane`, `RunBanner`, Resume / New Run; snapshots `history-*` | History, Run ended, Resumed are distinct; resume is a new run |
| 05.8 | DONE | 0f24cc2; `PersistenceTests.aRunLiveWhenTheAppEnded…` | Nothing starts; a live run of an earlier launch is interrupted / unknown |
| 05.9 | DONE | `SQLiteSessionStoreTests.datesAreStoredInUTC`; `TimeSource` injected everywhere | UTC text with ms; launch / exit events real |
| 05.10 | DONE | `TranscriptTests` (denied write, missing segment, cut record), `PersistenceTests.aRecordingThatCannotBeWritten…` | Shown in the banner, the side panel and the sidebar; the run goes on |
| 05.11 | DONE | `SQLiteSessionStoreTests.aThousandSessions…` (31 ms), `PersistenceTests.aThousandSavedSessions…` (restore 55 ms, search ≤ 24 ms, Debug) | History shows a page at a time (2500 lines / 4 MiB), the newest first (PR 7 review) |
| 05.12 | DONE | 6cf999a; `ProjectListImport`, `ProjectListImportTests`; app wiring in `AppDelegate.prepareStore` | Real data only when the user launches the app (05.15) |
| 05.13 | DONE | lint; core 182; app 160 (146 run, 14 opt-in); Debug / Release (R01 after the PR 7 review fixes, C05 at the closing); snapshots and `cli-resume` before them; UI tests 24 passed, run by the user on fe015e1 (T14a) | The closing fixed two crash tests that left a store error in the log (C02–C04) |
| 05.14 | DONE | row de1eb16 in `validation/perf-smoke.md`; `Scripts/perf-store.sh`; `validation/05-persistence-history.md` | p95 +26% against 13008d7 analysed: the phase 04 code the same evening gives the same; 1000 sessions +30 ms at launch; 80 MB recorded, footprint +≤5.4 MB |
| 05.15 | DONE | T14a (UI tests, 24 passed on fe015e1); T14b and C01 (the user's steps 2–4 "ok" on 2026-10-16 06:42–06:50; the import of 4 projects kept as `projects.imported-20261016T034206Z.json`, two relaunches `alreadyImported`, no error of the Release app) | The user's data folder only listed, never read or changed by the agent |
| 05.16 | DONE | ADR-004 (extended), INDEX, DATA-MODEL, ARCHITECTURE, CLI-INTEGRATION, UX, DESIGN-SYSTEM, RISKS (Q07, Q31–Q33), BUILD, app/AGENTS, report, STATUS, ACCEPTANCE |  |

## Environment

- Dirty files / changes by other authors: none (clean working tree at ee8a948).
- macOS / CPU / RAM: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB.
- Xcode / Swift / SDK / scheme: Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; project `app/AIDesk.xcodeproj`, scheme `AIDesk`.
- Engine / library / CLI versions: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d, new), the system SQLite; Claude Code 2.1.300, Codex CLI 0.162.1.

## Implemented

- **Store (`AIDeskStore`, GRDB 7.11.1).** `SQLiteSessionStore` (one `DatabasePool`, WAL, foreign keys, private files, a newer database refused, online backup, a TRUNCATE checkpoint at Quit), migrations `v1-projects` / `v2-sessions-runs-events` / `v3-recordings-view`, `StoreRecords` (rows ↔ domain, damaged rows refused), `ProjectListImport` (05.12), `StoreSeed` (P-A data). `verify-dependencies.sh` checks GRDB; lint keeps GRDB out of the domain.
- **Domain (AIDeskCore).** `SessionStore` contract of phase 05 (`savedState`, sessions, runs, events, layout, project views, recording index, removable recordings), `InMemorySessionStore`, `Session(restoring:)`, `RunLifecycle(restoring:)` and `markLostAfterRestart`, `Run.resumed` / `Run.recording`, `RunRecording`, `TranscriptSegment`, `WindowLayout`, `ProjectView`, `SavedState`, `SessionEvent.Kind.providerSessionChanged`, `LaunchRequest.resume` (the resolver builds `claude --resume <id>` and `codex resume … <id>`), `JSONProjectStore.readList`. `Transcript/`: `TranscriptFormat` (v1), `TranscriptRecorder` (IO thread, 64 KiB / 1 s, 4 MiB segments, per-run limit, failures counted, no descriptor between writes, events in order, the recorded size once a second, `performFileWork` for removal and reconciliation), `TranscriptReader` (pages of lines and bytes, problems reported), `TranscriptArchive` (LZFSE with read-back, reconciliation after a crash, an empty segment of a crash completed, sizes, removal), `TranscriptPolicy`.
- **Runtime.** `PTYTerminalView` replaces `LocalProcessTerminalView`: the run's own `LocalProcess` gives each output batch to the recorder, then to the view's parser, on SwiftTerm's IO thread (backpressure kept). `HistoryTerminal` replays a page of a recording read-only, into a new terminal outside the window. `EventSocketServer` reports a failed `accept` and pauses when out of resources; a connection that went away is skipped.
- **App.** `StoreWriter` (one ordered write queue for projects and sessions), `SessionPersistence` (batches of 300 ms, recorders, reconciliation, the total limit, deletion with the recordings), `AppModel+Persistence` (restore without starting anything, the event log, history, `startNewRun(resuming:)`, the reference following the newest the agent reports, Quit), `SessionItem` (several runs per session, restored runs, event sequences continuing), `RecordingSettings`, `ShellState.layout`. `ProjectList` saves a project as it is when the write runs. `LaunchOptions.openStore()` (the user's database, `--data-root`, perf-smoke's own directory, memory for the test host; a database that cannot be opened is never replaced), `AppDelegate.prepareStore()` (the import, `--seed-store`), `finishSaving()` at Quit.
- **UI.** `HistoryPane` and `RunBanner` (History · read-only, Run ended; Resume <agent>, New Run, Earlier Output / Later Output; what the recording lacks on the warning colours), `FeedbackChip` (History, Resumed), Session menu items, delete dialogs with the recordings' size, store / recording problems in the sidebar, the side panel's recording and resumed facts, the popup's "interrupted", Settings → Terminal history. `DESIGN-SYSTEM.md` "History and resume" (no new token).
- **Tests and tools.** Core +45 (182), app +37 (160; the PR 7 review added core 5 and app 13; `RecordingTests`, `PersistenceTests`, `ProjectListTests` on SQLite, `RealCLIResumeTests` opt-in, snapshot `historyAndResume`), `PersistenceUITests` (light and dark), `Scripts/test.sh cli-resume`, `Scripts/perf-store.sh`, perf-smoke's large-output stage, `--perf-launch`, `--seed-store`.
- **Contract changes (recorded here, as `app/AGENTS.md` asks).** `SessionStore` gained `savedState()`, `save([Session])`, `deleteSession`, layout / view / segment methods and the recording limit queries; `AppModel.init(store:recordings:recordingSettings:…)` replaces `projectStore:`; `ProjectList(writer:…)`; `SessionItem.applyAgent` returns the event too; `PTYSessionRuntime.start(_:as:size:recorder:)`.

## Review of PR 7 (2026-10-16)

Two reviews of the branch at bef3616 (Claude's `/code-review`, 15 findings; another agent's, 7 findings with reproductions in `app/build/review-pr7/`) found 16 distinct problems. All are fixed, each with a test that fails without its fix where a test can show it (`PersistenceTests` "Review of PR 7", `RecordingTests.aReplayInAWindow…`, `TranscriptTests`, `EventSocketAcceptTests`):

- **Recorder events in order.** Each event reached the main actor in its own task, so an older report could follow a newer one. The recorder now reports under its lock, through one ordered channel per recorder; the special cases that ranked segment states and kept `complete` are gone. The channel ends with `finished` after the last compression; then the total limit is checked, so a finished recording counts at once (it was checked before the run's final state and segments were saved, and never again).
- **History.** A history of a run lost in a crash stayed empty: the pane loaded once, before the reconciliation knew the size; it loads again when the recording has output. The recorded size of a live run is reported once a second (the side panel showed zero). "Load Earlier Output" replayed the whole run into 5000 lines of scrollback, kept every record in memory and could run twice at once; the history now pages (2500 lines / 4 MiB, Earlier / Later), keeps no records, loads one page at a time, and replays each page into a new terminal outside the window, so the recorded sizes apply (they were ignored once the pane was in a window). Only the histories the panes show are kept.
- **Writes.** Removing a project with sessions wrote its view after its row was deleted (a foreign key error in the sidebar); a layout or a tab set back to the saved value before the batch wrote the value in between (the restore sets the sizes one by one); a deleted session's late reports (a title, the last compressed segment) were written again; a recording removed by the total limit could come back through a batch made before the removal or through the reconciliation of the same run. Deletion and the limit now remove files on the recordings' queue after its compressions and reconciliations; reconciliation runs there too and checks the limit when it is done.
- **Launch and Quit.** A launch stopped while it was resolved started for the session's next run after New Run (its old run ID in the environment); it now checks its own run. A Codex New Run without a hook kept the previous conversation's reference, so Resume reopened it; a new conversation without a reference now has none (a launch that never started keeps it). Quit skipped runs whose end event was still on its way; it now asks the runtime, and writes what a still-live run printed.
- **Smaller.** An empty segment file of a crash (created, header not yet written) is completed as an empty segment instead of being reported as damaged; the delete dialogs measure the recordings off the main actor.

Checks after the fixes: `Scripts/check.sh` passed (lint; core 182; app 160, 146 run and 14 opt-in; Debug and Release); the user ran the 24 UI tests on fe015e1, 0 failures. Not run again: perf-smoke (the recorded-size report adds at most one main-actor event a second per recording run), `cli-resume` (paid).

## Closing the phase (2026-10-16)

Branch `phase-05-close` from `main`, fast-forwarded to `origin/main` 3ac3a09 (PR #7 merged). Details and commands: `validation/05-persistence-history.md`, "Closing the phase" (C01–C06).

- **The user's checks 2–4** ("Running and manual checks"), done on 2026-10-16 06:42–06:50 with the Release app: "ok" for each. The traces agree, read without opening the user's data or recordings: the data folder has `metadata.sqlite` (with its WAL and shared memory, 0600), `projects.imported-20261016T034206Z.json`, `transcripts/` and `sockets/` (0700) and no `projects.json`; the unified log has the import of 4 projects at 06:42:06, `alreadyImported` at the relaunches of 06:44 and 06:46, Quit stopping 3 live runs at 06:44 and 06:45, and no error or fault of the Release app (C01).
- **The errors in the log between 06:08 and 06:12** came from the Debug test host during the PR 7 review fixes, before fe015e1 and before the user's import (C02). The two foreign key errors are the review tests run with their fixes taken out (R02). "The login shell of this user is not set" is `historyIsTheRecordingAndResumeIsANewRun`, whose app has no login shell by design. The UNIQUE error on `sessionEvent (sessionId, sequence)` still came on 3ac3a09, from two tests that "crash" a first launch and start a second one on the same database: the first launch stayed alive in the test process and, when the test stopped its fixture process at the end, wrote the run's end with an event sequence the second launch had already used. A crashed app writes nothing more, so the tests now give the first launch a `CrashableStore` that drops its writes after the crash, and assert that neither launch has a write problem (red before, green after, 10 iterations); a third test asserts the log goes on after a restart with no number used twice (C03, C04). Only tests changed; the app's sources are fe015e1's.
- **Seen, recorded:** two AIDesk processes on one data directory would collide the same way (RISKS Q34, phase 10: a lock and what the second process shows). The data folder (0755) and the imported file (0644) keep the modes phase 03 gave them; `Application Support` above them is 0700, so other users cannot reach them; the agent changed nothing there.

## Not implemented

- No `TerminalCheckpoint`: SwiftTerm 1.99.0 cannot save or restore its state; the recording is the only source of a replay (ADR-004). A replay that starts in the middle of a program's screen may miss that screen's modes; a pane narrower than the recorded grid re-wraps it.
- The attention queue is not restored after a restart (the agents of the earlier launch report nothing); `attentionSince` / `attentionReadAt` are not stored.
- Search inside past output, export of a recording, a manual backup command, an age limit for recordings, excluding them from Time Machine: phase 11 decides the retention with the user; phase 08 adds the timeline and the errors of an unavailable resume (the resume itself works now).
- The descriptor budget (RISKS Q33): about 40 live runs fit in the default soft limit of 256; the 60 PTYs of P-D need a decision in phase 09.
- Disk full, sleep / wake with recordings: phase 10.
- No guard against a second AIDesk process on the same data directory (RISKS Q34): phase 10.


## Decisions

- The user's answer (2026-10-15): after `/clear` in Claude Code, `claude --resume` gets the **newest** session ID Claude reported through its hooks (as Codex already follows `/new`); the earlier IDs stay in the event log; without hooks the reference stays the launch's `--session-id`, labelled as such.
- The user's constraints for this phase (2026-10-15): the user's real data in `~/Library/Application Support/dev.aidesk.AIDesk/` is never touched by tests; the import of `projects.json` on real data happens only when the user launches the app (manual check, told in advance which file is renamed and where it goes); recordings stay local, user-only permissions, no raw stdin, no full environment; the archive format and default quotas are proposed in ADR-004, the final retention is decided with the user in phase 11; a restart never starts a CLI by itself; history (read-only), provider resume and a live run are distinguishable; new UI uses DesignTokens and the Islands components.

- Routine decisions (ADR-004, "Phase 05"): a store target next to `AIDeskCore`; three named migrations so an upgrade is tested; batches of 300 ms through one ordered writer; recordings in files (format v1, 4 MiB segments, LZFSE once closed), captured through the app's own `LocalProcess` because SwiftTerm 1.99.0 shows no bytes; no checkpoints (the engine has none); proposed quotas 256 MB per run and 2 GB in total, no age limit (the user decides in phase 11); the recording holds what the terminal shows (the echo of typed text included), never the input written to the PTY; a restored run that was live is `unknown` / "interrupted"; the attention queue starts empty after a restart; New Run for a shell or an agent without a reference.

## Checks

`validation/05-persistence-history.md`: T01–T14b PASS; review R01–R03 PASS, R04 NOT_RUN; closing C01, C03–C05 PASS, C02 explained, C06 NOT_RUN (only tests changed). perf-smoke row de1eb16: RSS 85.5 MB, descendants 32.3 MB, CPU 10.22%, switch p95 37.4 ms, 1 renderer; against 13008d7 the p95 +26% is the evening's state of the Mac (the phase 04 code then: 37.0 ms); large output: 78 MB recorded in 3.2 s, 2.8 MB on disk, footprint +≤5.4 MB. Launch with 1000 sessions: 272–281 ms to the drawn window (empty 244–257 ms), restore 27–36 ms. Real CLIs: `cli-resume` passed for both (Claude's `/clear` on the second run). Global CLI configs unchanged. Commands:

```sh
cd app
Scripts/lint.sh
Scripts/check.sh                       # lint, core + unit, Debug, Release
Scripts/verify-dependencies.sh         # GRDB and SwiftTerm pins, clean resolve
Scripts/test.sh snapshots              # pictures, opt-in
Scripts/test.sh cli-resume             # real CLIs, paid, opt-in
Scripts/test.sh ui                     # needs the user's Automation Mode approval
Scripts/perf-smoke.sh --phase 05 --record
Scripts/perf-store.sh
```

## Running and manual checks

Build: `cd app && Scripts/build.sh Release`; the app: `app/build/DerivedData/Build/Products/Release/AIDesk.app`. Fixture folder for the CLI checks: `/private/tmp/aidesk-fixtures/phase-00/proj-a` (Claude's trust from phase 00).

Manual checks 05.15 (the user):

1. **UI tests with Automation Mode.** `cd /Users/macbook/Sites/aidesk/app && Scripts/test.sh ui`, approve the system prompt (password / Touch ID), do not use the Mac meanwhile (about 9 minutes). Expected: "Executed 24 tests, with 0 failures" (the 22 of phases 02–04 and 14, plus `PersistenceUITests` light and dark: three seeded sessions, Quit with "Stop and Quit", a relaunch on the same data shows the three tabs, the session shown before with a "History" label and banner, no run started; New Run starts a new run).
2. **The import of your project list and a restart from Finder** (no paid request). Before: quit any running AIDesk. `open -R app/build/DerivedData/Build/Products/Release/AIDesk.app`, double-click it. At this first launch the app imports `~/Library/Application Support/dev.aidesk.AIDesk/projects.json` into `metadata.sqlite` in the same folder and renames the file to `projects.imported-<UTC time>.json` there (kept, never deleted; Finder: Go → Go to Folder… → `~/Library/Application Support/dev.aidesk.AIDesk/`). Expected: your projects with their names, groups and pins; no problem banner. Open a few sessions (Shell, Claude Code, Codex) in two projects, rename one, close one tab, open a split in one project, drag the side panel wider, type something in a shell (for example `echo history-check`), let an agent answer one short prompt if you like. Quit (⌘Q → "Stop and Quit"). Launch from Finder again. Expected: the same projects, tabs, titles, the selected project and session, the split and the panel width; every tab shows "History" with the output it had, read-only (typing goes nowhere); "runs started 0" and "live runs 0" in the side panel; no CLI started by itself; the popup (⌘E) lists the sessions with their ended states ("exited (0)", "ended").
3. **Resume Claude Code and Codex from the saved session** (one short paid request each if you prompt them): in a restored Claude Code session press **Resume Claude Code** in the banner: Claude starts with `--resume`, shows the earlier conversation, the pane header says "Resumed"; the same for Codex (**Resume Codex**, `codex resume`). A shell offers **New Run** only. Optional: `/clear` in the resumed Claude, Quit, relaunch, Resume again → the conversation after `/clear` (the empty one) comes back, not the one before it (your decision).
4. Optional: Settings (⌘,) → Terminal history shows "Keep at most 2 GB" and the space used.

If anything differs, the handoff's "Next actions" lists where to look: the sidebar banner, the side panel's "recording" fact, the unified log (`/usr/bin/log show --last 10m --info --predicate 'subsystem == "dev.aidesk.AIDesk"'`, categories `store`, `persistence`, `lifecycle`).

## Dogfooding: what to trust AIDesk with now, and what not yet

Phase 05 is the checkpoint "full dogfooding on a limited set of projects" (`ROADMAP.md`). The criteria for a working day:

**Can replace the PhpStorm terminals now**

- The agent terminals of several projects: Claude Code, Codex and shells in real terminals (input, line breaks, paste, drop, Ctrl keys under the Russian layout), many tabs per project, the popup and ⌘K across projects, a split of two sessions.
- Knowing which agent waits or finished, in any project: the status dots, badges, the Attention section, macOS notifications, the Dock counter, ⇧⌘U (phase 04, hooks on).
- Quitting and coming back: the projects, tabs, titles, selected sessions, split and panel sizes are restored; every ended session keeps its output to read (the history), and an agent conversation continues with Resume (the CLI's own `--resume` / `resume`). After a crash of the app the same, with the run shown as interrupted.
- The terminal output of the day on disk, compressed, within 256 MB per run and 2 GB in total, readable by you only; a loss (a full disk, the limit) is shown, never hidden.

**Keep PhpStorm (or the CLI itself) for, until the named phase**

- Reading and editing code, the project tree, file search — phase 06.
- Git status, diffs, commits, worktrees — phase 07 (and the commit question before it).
- A timeline of a session with task durations and notes; an error message for a resume the CLI refuses — phase 08.
- Processes that must survive Quit: Quit stops every run after asking (ADR-002); dev servers in a shell session stop with the app. After a crash of the app its runs are gone (resume brings back the agent's conversation, not the process).
- Searching inside the terminal output of past runs (only titles, agents and folders are searched); exporting a recording.
- Unread attention after a restart: the queue starts empty (the agents of the earlier launch report nothing).
- Scale and long days: 30+ live agents, a full day's soak and the disk growth of busy TUIs are measured in phase 09; the retention defaults are decided with you in phase 11.

**Stop and report if** an input is lost or goes to another session, a session starts by itself after a launch, a restored tab shows another session's output, a history is missing without a banner saying why, the app takes noticeably more CPU than the PhpStorm terminals on the same agents, or `~/Library/Application Support/dev.aidesk.AIDesk/transcripts` grows faster than a few hundred MB a day.

## Next actions

Phase 05 is DONE. The branch `phase-05-close` (the closing commit on top of 3ac3a09) is not pushed: the user pushes it and opens the PR. The next ready phases are 06 (tree, file search, editor; needs 03) and 08 (timeline, dates, resume; needs 04 and 05); the recommended order takes 06 first. Phase 10 takes RISKS Q34 (a second process on the same data directory).

## Completion criteria

- [x] After a restart the list / context / available history are restored — `PersistenceTests` (T08, C03), `PersistenceUITests` (T14a, 24 UI tests by the user), the user's Finder restarts with the real data (T14b, C01).
- [x] History and resume are distinguishable in the interface — History / Run ended banners, the History and Resumed labels, the resume as a new run (T08, T09, T10); the user's restored sessions and Resume of Claude Code and Codex (T14b step 3).
- [x] The archive does not grow in RAM without a limit; loss of a recording is not hidden — T07 (60 000 lines on disk, 5000 in the terminal; the per-run limit and a denied write counted and shown), T08 (shown in the window), T12 (80 MB recorded, footprint +≤5.4 MB).
- [x] Migrations and failures are checked; the dogfooding criteria are described in the handoff — T05, T06, T07, T08; "Dogfooding" above.
- [x] The phase 03 project list is imported into SQLite without loss (05.12) — `ProjectListImportTests` (T06); the user's real file: 4 projects with their names, groups and pins, kept as `projects.imported-20261016T034206Z.json`, not imported again at the relaunches (T14b, C01).
