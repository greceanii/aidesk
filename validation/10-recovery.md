# Validation report 10 — recovery, failures and app lifecycle

Date / commit: 2026-10-22; phase start 24c3b6b (branch `phase-10` from `main` fast-forwarded to `origin/main`), see `git log`.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, built-in Retina 120 Hz × 2; Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the checks, Release for the measurements.
Engine / CLI versions: SwiftTerm 1.99.0 (2dad6a1); Claude Code 2.1.308, Codex CLI 0.163.0 at 22 October; Claude Code 2.1.311, Codex CLI 0.164.0 for T20 (27 October).
Fixture paths used: temporary folders of each test (`aidesk-tests-*`, `aidesk-files-*`, `aidesk-recovery-*`, `aidesk-perf-typing.*`, `aidesk-volume-*` disk images); the CLI fixture `/private/tmp/aidesk-fixtures/phase-00/proj-a`. The user's data in `~/Library/Application Support/dev.aidesk.AIDesk/` was never read or touched; the user's running AIDesk (pid 40397) was never signalled — every script signals only the PIDs it started.
Raw data: `validation/10-recovery/raw/` (outside Git); the measurements' JSON in `app/build/perf-typing/`, `app/build/perf-smoke/`.

## Checks

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `Scripts/check.sh` at the start (24c3b6b) | Green baseline | Core 288, unit 252, Debug and Release built | PASS |
| T02 | `swift test --filter DataDirectoryLockTests` (Q34, 10.2) | A second holder refused with the holder's PID; 0700 / 0600; released with its holder; a holder killed with SIGKILL leaves no stale lock; the descriptor close-on-exec; an unmakeable folder reported | 5 of 5 passed | PASS |
| T03 | `Scripts/test.sh recovery` → `second-copy` (Q34): copy A with three live fixture runs; copy B on the same `--data-root` with `--already-running-quietly` | B quits at once, names A, writes nothing (no file, no socket, no event, no run interrupted); A's runs keep running | "quit in 0.1–0.2 s, exit 0, named pid …; 0 files, 0 events, 0 interrupted, the first copy's 3 runs still running" (5 runs over the phase) | PASS |
| T04 | Mutation: `lockDataDirectory()` made to return nil, Debug built, T03 again | T03 fails | "FAIL second-copy: the second copy did not quit" | PASS |
| T05 | `recovery` → `kill-ui-children`, `kill-ui-restart` (10.3): `kill -9` of A, then a relaunch with `--perf-launch` | The runs' programs end with the app (the PTY closes); the lock is free; the relaunch restores 3 sessions with their runs interrupted (`unknown`, a `runInterrupted` "the app ended while the run was live") and starts nothing | "3 run programs ended with the app"; "relaunched in 2.4–2.5 s: 3 sessions restored, 3 runs interrupted (unknown), 0 runs started, problem ''" | PASS |
| T06 | `recovery` → `events-after-restart` (10.8): after the kill, a copy with `--seed-agent-sessions 1`; a hook `UserPromptSubmit` played through the real `aidesk-hook` | The killed copy's socket removed at that launch; the new copy listens; the hook accepted and logged | PASS as stated | PASS |
| T07 | `swift test --filter StoreRecoveryTests` (10.5): crash copies of a fixture database — garbage after the last WAL frame, and the WAL cut 1500 bytes inside its last frame | Every committed write kept, the cut loses at most its last transaction, the database writable again with the next sequence | 1 of 1 passed (with T08's test) | PASS |
| T08 | `swift test --filter "DiskFullTests\|StoreRecoveryTests"` (10.6) on a 4–6 MB HFS+ image (`hdiutil`, `-nobrowse`, detached at the end): a file save, a draft, a terminal recording, SQLite appends | Each fails with the reason (“No space left on device” / SQLite “full”), leaves what was there (the file, the previous draft, no temporary file), the recording stops visibly with the lost bytes counted; the store works again once there is room | 4 of 4 passed; `hdiutil info` shows no image left | PASS |
| T09 | App `DiskFullTests.aFullDiskIsVisibleEverywhereAndHoldsNothingInMemory` (10.6) — the app on an 8 MB image: a ticker session recording, an open file autosaved, the session renamed while the disk is full | The recording `failed` with lost bytes, the run goes on, `persistence.problem` set, the editor's save fails once with "space" and no retry, the write queue empties; room again → the next edit saves, the store writes | 1 of 1 passed | PASS |
| T10 | Write denied (10.6): core `aSaveOnAFullDisk…` sibling tests of phase 06 (`a denied folder`), phase 05 `aRecordingThatCannotBeWrittenIsShownAndTheRunGoesOn`, app `AutosaveTests.aDeniedWriteIsShownOnceAndKeptAsADraft` (the file's folder 0555 while typing) | Banner with the reason, one attempt per edit, no loop, the text in the buffer and its draft; writable again → saved, the draft gone | Passed in the unit runs | PASS |
| T11 | Missing archive (10.6): phase 05 core `theNewestPartIsLoadedFirstAndAMissingSegmentIsReported`, `aRecordCutByACrashIsNotAnError`, `reconciliationRepairsTheTailOfARunTheAppLost`; interrupted migration: `aFailedMigrationRollsBackAsAWhole` | A missing segment and a cut record are said in the history banner, never a crash; a failed migration leaves the old schema | Passed in every core run of the phase | PASS |
| T12 | `swift test --filter DraftStoreTests` (10.7) | Round trip with Unicode and CRLF, 0700 / 0600, a name without the path, a write cut by a crash keeps the previous draft, damaged and newer drafts skipped and left, a denied folder reported | 4 of 4 passed | PASS |
| T13 | App `AutosaveTests` (10.11, 10.7; 8 tests): a pause writes once keeping CRLF and 0640 and nothing while typing; a buffer typed back to the disk writes nothing; ⌘Z across autosaves (`NSTextView.insertText` + `undoManager.undo()`); focus loss, a file switch and a close write at once and close without a question; an agent's change is never overwritten (conflict, autosave paused, Overwrite explicit); a denied write once, kept as a draft; Revert to Opened Version; own writes list no folder; drafts after a crash: Restore, a changed file a conflict, Discard | All pass | 8 of 8 passed | PASS |
| T14 | Mutation: the own-write filter of `filesChanged` removed, `ownWritesCauseNoStormOfTreeUpdates` run | Fails | "ownWriteReports → 0 > 0" and "listingsStarted → 4 == 1" failed | PASS |
| T15 | App `WakeTests.aWakeFindsWhatChangedWhileTheWatcherSlept` (10.8): the watcher stopped (the events of a sleep never arrive), files changed, `systemDidWake()` | A clean document follows the disk, an edited one becomes a conflict, the tree lists the new file | 1 of 1 passed | PASS |
| T16 | Clock / zone / CLI crash / folder gone (10.8): the phase 02–08 tests `externalSignalIsReportedWithItsName`, `leftoversOfALeaderThatEndedStayTheRunsUntilStopped`, `aMissingDirectoryIsNotReplacedByAnother`, `aClockSetBackDoesNotMakeEveryReportStale`, `aClockSetBackDoesNotChangeTheMeasuredLength`, `theSameMomentInTwoZones`, `aWorktreeDeletedOutsideIsUnavailableAndNothingIsRebound`, `aRefusedResumeAndAnUnavailableOneSayWhy` | Pass unchanged | Passed in every full run of the phase (T21) | PASS |
| T17 | `DiagnosticReportTests`, app `DiagnosticsExportTests` (10.9): fixture data with a token in the project folder, the session title, the program's output and its environment, a note with a PIN, a store problem naming a path | No path, name, note, output, environment variable or token in the report; versions and counters present | 2 of 2 passed | PASS |
| T18 | `Scripts/perf-typing.sh` and `--control` (10.10, 10.11), Release, Changes tab shown, tree listed, 60 s per stage | Saving as you type adds no load when nothing is typed, no storm of Git or tree work while typing | Below ("Typing") | PASS |
| T19 | perf-smoke v2, interleaved A/B with 24c3b6b | No regression above the `PERFORMANCE.md` threshold | Below ("perf-smoke") | see below |
| T20 | `Scripts/test.sh cli-kill` (10.3, 2026-10-27, at the user's go): the real Claude Code 2.1.311 and Codex CLI 0.164.0, one short paid turn each in `/private/tmp/aidesk-fixtures/phase-00/proj-a` (recreated: macOS had emptied `/private/tmp`), the kill played in the test process, restart on the same database, resume | The killed run interrupted, nothing started, resume offered; the resume in the original folder shows the conversation; its hooks attached to the new launch | Claude: every check passed — "kill: 5 processes in the tree, 0 alive 5 s after SIGHUP", interrupted (`unknown`), 0 runs started, the same reference, resumed in the fixture folder with the word shown, SessionStart of the resume reached the new launch, exit 0, 2 runs saved. Codex: "11 processes in the tree, 2 alive 5 s after SIGHUP" (its MCP servers in their own group; RISKS Q22, accepted by the user), interrupted, 0 started, resumed in the fixture folder with the word shown; the one failed expectation was the test's own: it waited for a SessionStart, which Codex sends only with the first prompt (phases 00, 04, 05). A request-free launch of Codex 0.164.0 through the app confirmed it (hooks `attached`, no event in 5 s without a prompt; temporary test, not kept); the test now asks Codex for its hooks attached to the resumed launch (4503b92) and was not paid for again. Global CLI configs: SHA-256 of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json` the same before and after. Screens: `validation/05-persistence-history/raw/cli/*-kill-*.txt`, notes `raw/cli/notes.txt` | PASS (after a test fix) |
| T21 | `Scripts/check.sh` on 7727ed5 | Lint, core, unit, Debug, Release | Core "303 tests in 57 suites passed", unit "263 tests in 40 suites passed", Debug and Release "BUILD SUCCEEDED" | PASS |
| T22 | `python3 design/scripts/contrast.py`; both artifacts compared with the phase 15 versions before the change (every changed path read back: equal), published (system `1792691800-142c`, prototype `1792691857-a419`, the installed copy copied server side from the system), read back and compared byte for byte with `design/` | No page edit lost; the published files equal the repository | "220 pairs in 2 themes, 0 failed"; before: 12 / 12 and 8 / 8 equal (the prototype's `1792691557-7f3e` was a release of the type's own files); after: system 11 / 11, prototype 13 / 13 equal | PASS |
| T23 | UI tests: `FilesUITests` rewritten (save as you type, conflict, Quit without a question, a draft after a crash); the rest unchanged | Pass in both themes | Built (`build-for-testing` succeeded); not run: needs the user's Automation Mode approval | NOT_RUN |

## Review of PR 15 (fixes after 410bb5c)

Two reviews of PR 15 (a code review and a second agent's report with regression tests, `app/build/pr15-review/`) found 15 problems; the overlapping ones are merged below. Each is fixed and covered:

| Problem | Fix | Covered by |
|---|---|---|
| Restore Changes over a file changed meanwhile: an ordinary save, the watcher's next check or the next launch's draft took the other version for its base (P1) | The recovered text keeps the draft's baseline; a recovered conflict is not re-checked until Discard | `DraftRecoveryTests.aRestoredConflictIsNeverSavedOverTheOtherVersion`, `discardingARecoveredConflictShowsTheFileAndAllowsSaving`; `AutosaveTests.aDraftComesBackAfterACrashWithRestoreAndDiscard` unchanged |
| A copy that could not open the lock file opened the data anyway and marked the first copy's live runs interrupted (P1) | `.unavailable` opens nothing of the data: in-memory store, no recordings, drafts, preferences or event socket; the window says why (ADR-002) | `Scripts/test.sh recovery` → new `unlocked-copy` (the lock file made 0400 beside a live copy) |
| A draft whose file was deleted, became binary, too large or not UTF was unreachable (P2) | Its text opens as a recovered conflict: Save to Recreate in the draft's encoding and line endings (now kept in the draft), Overwrite, or Discard (the file as it is) | `DraftRecoveryTests.aDraftOfADeletedFileComesBackAndRecreatesIt`, `discardingTheDraftOfADeletedFileShowsItIsGone`, `aDraftOfAFileThatIsNowBinaryIsShownAsAConflict` |
| A draft write that failed was silent and counted as written (P2) | Counted apart (`failedDraftWrites`), said in the editor's banner, not retried in a loop | `DraftRecoveryTests.aDraftThatCannotBeWrittenIsSaid` |
| Cancel at Quit's live-session question after "Discard Changes and Quit" had already deleted the drafts (P2) | The drafts go only after every Quit question is answered | Control flow of `AppDelegate.mayQuit` (modal sequence not driven by a test) |
| The own-write filter hid another program's delete or rename of a just-saved file | A report is the app's own only while the file is still the version the app wrote | `OwnWriteTests.aDeleteRightAfterAnAutosaveIsNotTakenForTheAppsOwnWrite`; `ownWritesCauseNoStormOfTreeUpdates` unchanged |
| The diagnostics export's draft listing removed temporary files of writes under way | Listing removes nothing; leftovers are removed at launch only (`removeLeftovers`) | `DraftStoreTests.aWriteCutByACrashKeepsThePreviousDraft` |
| With save as you type off, unsaved changes could not be dropped without a write | ⋯ → Discard Unsaved Changes… (confirmation) reads the file again, writes nothing | `DraftRecoveryTests.unsavedChangesAreDiscardedWithoutAWrite` |
| Settings showed 1.25 s as "1.2 s" | `%g` | Read |
| Any window closing (an alert, a panel, Settings) flushed mid-typing | Only the main window | Read |
| Draft dates lost their fractions, so the base version never compared equal | Exact seconds (`deferredToDate`) | `DraftStoreTests.aDraftKeepsTheExactVersionAndTheFormatOfItsFile` |
| A third copy of the write loop, without the folder's fsync | `DraftStore` uses `LocalFileWorkspace.writeAll` / `syncDirectory` | Core tests |
| Quit flushed dirty files one after another | Side by side (a task group; each document keeps its own order) | `theFocusLeavingAFileSwitchAndACloseWriteAtOnce` |

Checks (2026-10-22, same environment): `Scripts/lint.sh` no findings; `Scripts/test.sh core` "304 tests in 57 suites passed"; `Scripts/test.sh unit` "273 tests in 43 suites passed" (a first run had one failure in `GitWatcherTests.aProjectInsideALargerRepositoryFollowsTheWholeRepository`, which touches none of this code; it passed alone and in the full rerun); `Scripts/test.sh recovery` 5 of 5 PASS; `Scripts/build.sh Release` succeeded. UI tests not run (Automation Mode).

## Typing (T18)

`Scripts/perf-typing.sh` on 264d62d's code (results `app/build/perf-typing/20261022-210113`, control `…-210520`). Every stage runs the harness's own 125 ms loop, so "idle" includes it. CPU is the app's over 60 s; disk is what the kernel counts as written by the app.

| Stage | Save as you type | CPU | Disk | File saves | Drafts | Git commands | Tree listings | Watcher reports | Worst main-thread stall |
|---|---|---|---|---|---|---|---|---|---|
| idle | on | 0.74% | 0 KB/min | 0 | 0 | 0 | 0 | 0 | 5.8 ms |
| continuous 8 chars/s | on | 3.80% | 44 KB/min | 0 | 11 | 0 | 0 | 0 | 12.7 ms |
| bursts 3 s / 2 s pause | on | 4.16% | 72 KB/min | 12 | 6 | 11 | 0 | 13 (13 own) | 10.7 ms |
| idle | off (control) | 1.00% | 0 | 0 | 0 | 0 | 0 | 0 | 60.3 ms |
| continuous | off | 3.70% | 0 | 0 | 0 | 0 | 0 | 0 | 22.2 ms |
| bursts | off | 3.49% | 0 | 0 | 0 | 0 | 0 | 0 | 35.2 ms |

Reading: the editing itself (layout, line index, highlighting) costs ~3.5–3.7% of a core at 8 characters a second; saving as you type adds +0.1% while typing without a pause (a draft every ~5 s) and +0.7% with pauses (one atomic save per pause, the Git status it causes while the Changes tab is shown, debounced); with nothing typed it adds nothing (0 bytes written, 0 commands). The app's own saves listed no folder (0 tree listings) and caused one Git status each, never a storm. The control run's main-thread stalls were measured on a busier Mac (load 7–11).

## perf-smoke (T19)

Filled in when the interleaved runs end (below).

## Code quality

`Scripts/lint.sh` (`swift format lint --strict`, layering, design tokens): clean after every commit. No new compiler warnings (warnings are errors in the app; `swift test -Xswiftc -warnings-as-errors`). Self-review of `git diff 24c3b6b..HEAD`: no debug code; found and fixed in the review: the Quit question with save as you type off (it said "could not be saved" for files never saved), the reason given for a recovered draft at Quit, and the control measurement leaving its text unsaved (its Quit waited on the question; the test copy was ended by its PID).

## Manual checks

The handoff's "Manual checks for the user", 2026-10-27. The traces were checked without reading the user's data or recordings: the unified log (subsystem `dev.aidesk.AIDesk`), who holds `AIDesk.lock` (`lsof`), whether `drafts/` exists in the data folder.

| Check | Result | Evidence |
|---|---|---|
| M1 · UI tests (Automation Mode) | PASS | `Scripts/test.sh ui` on 62f4f10 + 4503b92: 36 run; the four failures of the first run (the Tabs popup ×3, the window move and zoom ×1) came from a macOS privacy prompt another app raised at 06:32:28 over the test window (UserNotificationCenter, a data access request for a Docker binary on behalf of PhpStorm) that swallowed the clicks; with the prompt gone the same base 24c3b6b passed them 6 / 6 and the current code 7 / 7 (no dialog in the log). Every test of the suite passed on the current code; `FilesUITests` (save as you type, the conflict, Quit asking nothing once written, the draft after a crash), `LaunchSmokeTests` and `PersistenceUITests` at the first run. |
| M2 · the Release `.app` from Finder | PASS (the user) | Projects, sessions and their history as before, nothing started; Help → Export Diagnostics… holds versions, settings and counters only. The log: the launch record says Release, the project list `alreadyImported`, no run started or marked interrupted. |
| M3 · a second copy beside it | PASS (the user) | The Debug copy (same bundle id, same data folder) showed "AIDesk is already running", Switch to AIDesk brought the Release window to the front, the Debug copy quit; the Release copy's sessions kept running. Its only log line: `another AIDesk (pid 73712) holds the data folder: quitting` — no event socket, migration or mark. `AIDesk.lock` held by the Release copy (pid 73712) only; no `drafts/`. |

## Limitations

- The kill of T20 is played inside the test process (the store stops, SIGHUP to the CLI's leader, as the kernel sends when a terminal closes); T03–T06 kill whole app processes, with fixture programs.
- A restart of macOS and sleep / wake are manual checks (T15 covers the app's side of a wake: what the watcher missed).
- No helper and no reattach (ADR-002): A30 does not apply; nothing in the UI promises a live reattach.
