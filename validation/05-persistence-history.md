# Validation report 05 — SQLite, saved sessions and bounded terminal history

Date / commit: 2026-10-15; phase start ee8a948 (branch `phase-05` from `main` = `origin/main` ee8a948, the merge of PR #6 with phase 04). Automated checks on the commits of the branch (see `git log`), the final ones listed per check.
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, one screen (built-in Retina 120 Hz × 2); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the tests, Release for perf-smoke and perf-store.
Libraries: SwiftTerm 1.99.0 (2dad6a1), GRDB.swift 7.11.1 (b83108d, new), the system SQLite. Real CLIs: Claude Code 2.1.300 (`~/.local/bin/claude`), Codex CLI 0.162.1 (`/opt/homebrew/bin/codex`).
Fixture paths: test-owned temporary directories only (`$TMPDIR/aidesk-tests-*`, `$TMPDIR/aidesk-persistence-*`, `$TMPDIR/aidesk-recording-*`, `$TMPDIR/aidesk-snap-history-*`, `/tmp/aidesk-resume-*`, `$TMPDIR/aidesk-ui-*`, `$TMPDIR/aidesk-perf-*`), `app/Fixtures/`, for the real CLIs `/private/tmp/aidesk-fixtures/phase-00/proj-a`. No automated check reads or writes the user's `~/Library/Application Support/dev.aidesk.AIDesk/`: the store opens there only in a launch without `--data-root`, `--perf-smoke` or the test host.
Raw data: `validation/05-persistence-history/raw/` (outside Git): config checksums before / after, window pictures (`snapshots/`), real CLI screens and logs (`cli/`).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `cd app && Scripts/lint.sh` | No findings; the domain imports no UI framework and no GRDB; no raw colours outside `DesignTokens` | "swift format lint: no findings", "layering: AIDeskCore imports no UI framework", "layering: only AIDeskStore imports GRDB" (new rule), "design tokens: …" | PASS |
| T02 | `Scripts/verify-dependencies.sh` | SwiftTerm and GRDB exact; both lock files pin GRDB; a clean resolve gives the pinned commits | "SwiftTerm requirement is exactly 1.99.0", "GRDB requirement is exactly 7.11.1", "GRDB 7.11.1 at b83108d… in both", "clean resolve: SwiftTerm 1.99.0 at 2dad6a1…", "clean resolve: GRDB.swift 7.11.1 at b83108d…", "Package.resolved unchanged" | PASS |
| T03 | `Scripts/test.sh core` | Core and store tests pass, warnings as errors (GRDB included) | 177 tests in 31 suites passed (137 → 177 since phase 04, 99 in phase 03). New: `AIDeskStoreTests` (`StoreMigrationTests` 5, `SQLiteSessionStoreTests` 8, `ProjectListImportTests` 3), `TranscriptTests` (11), restore tests of `RunLifecycleTests` (2), the typed resume of `LaunchProfileResolverTests`. GRDB builds with `-warnings-as-errors` | PASS |
| T04 | `Scripts/check.sh` (lint, `test.sh core unit`, Debug and Release builds) | App tests pass; builds without warnings | Lint as T01; core as T03; app: 147 tests in 26 suites, 133 passed and 14 opt-in skipped by design (5 real CLI smoke, 2 real CLI attention, 2 real CLI resume, 1 real CLI theme, 4 window pictures); new: `RecordingTests` (5, nested in `RuntimeTests`), `PersistenceTests` (8), `RealCLIResumeTests` (opt-in), `SnapshotTests.historyAndResume` (opt-in), `ProjectListTests` on SQLite; "BUILD SUCCEEDED" for Debug and Release without warnings (only the known `appintentsmetadataprocessor` line); the full app suite also passed twice in a row before the last fixes (144 tests) | PASS |
| T05 | Migrations (`StoreMigrationTests`, 05.1) | A new database, an upgrade of an old schema, a rolled back failed migration, a newer database | A new database has the three migrations, WAL, foreign keys, the database / WAL / SHM 0600 and the directory 0700 in a path with a space, Cyrillic and 120 more characters; a `v1-projects` database with a project is upgraded in place and keeps it; a fourth migration that creates a table and a column and then fails leaves neither, nor its name; a database with an unknown migration (`v9-future`) is refused (`newerDatabase`) and not changed (read back read-only); a text file is reported and left as it is | PASS |
| T06 | Store (`SQLiteSessionStoreTests`, `ProjectListImportTests`; 05.2–05.4, 05.9, 05.11, 05.12) | Round trips, one transaction per event batch, cascades, a consistent backup, the recording index, UTC, 1000 sessions, the import | Every entity round-trips with Unicode and long paths (the agent status comes back unknown); the schema has no column for environment, input or output; a batch with a duplicate sequence writes nothing; deleting a session removes its runs, events and segments, deleting a project its workspaces and sessions; `backup(to:)` gives the state at the backup; dates are stored `2027-01-15 08:00:00.250` (UTC) on a Mac in UTC+3; the removable recordings are finished runs only, oldest end first; 1000 sessions in 50 projects read in 31 ms (Debug). Import: a `projects.json` with a Cyrillic path, a group and a pinned project comes in with the same IDs and fields, the file is renamed to `projects.imported-<UTC>.json` with the same bytes; a second run is `alreadyImported` even with a new `projects.json`; a damaged file is `unreadable`, left in place with the same bytes, nothing imported, and imported after it was fixed | PASS |
| T07 | Recordings (`TranscriptTests`, app `RecordingTests`; 05.5, 05.6, 05.10) | Bounded memory, every byte on disk, private files, the limit and failures visible, replay equal to the live terminal | Format: round trip, a newer version refused, an unknown kind reported, a cut record not an error. Recorder: segments contiguous, compressed (LZFSE), files 0600 and directories 0700; no descriptor held between writes (no open file of the recording after ten recorders wrote); output waits at most the flush interval; past the per-run limit a gap record and the lost bytes; a directory it may not write fails the recording only. Reading: the newest 250 bytes of 1000 load whole segments from offset 700; a deleted segment is reported. Reconciliation: a record cut by a "crash" is removed (20 bytes), the index rebuilt and compressed. Real PTY: 60 000 burst lines (4.9 MB) through a hidden terminal are on disk in order (101 KB compressed) while the terminal keeps its 5000 lines; the replay of `ansi-colors.sh` with a resize in the middle and of a 12 000-line burst equals the live buffer and screen rows; a denied recording leaves the run working (exit 0); text typed with echo off is not in the recording | PASS |
| T08 | App persistence (`PersistenceTests`, 05.3, 05.4, 05.7, 05.8, 05.10, 05.11) | A restart restores the list and context and starts nothing; a lost run is interrupted; history, resume, the log, delete, the limit, 1000 sessions | 8 of 8 passed: titles (Cyrillic), folders, tabs (visible / closed / archived), the active session, the split and its second session, the panel widths and the provider reference come back with `runsStarted == 0` and no live run; a run live when the first launch "crashed" is `unknown` / "interrupted: the app ended while it ran" with a `runInterrupted` event and its recording reconciled (bytes, history shows the output); the history of an ended run replays it and logs `historyOpened`; `startNewRun(resuming:)` makes a new run asked as a resume with `providerResumed`; hook events and the `/clear` change are logged in one gap-free sequence and a late `SessionEnd` does not take the reference back; Delete removes the rows and the recording, never the project folder; the total limit removes the oldest finished recording, never the recording one; a recording that cannot be written is shown and the run goes on; 1000 saved sessions restore in 55 ms with no terminal, and 7 popup searches over them take ≤ 24 ms each (Debug) | PASS |
| T09 | `Scripts/test.sh snapshots` (new `historyAndResume`) | Pictures of the history, the ended run and the interrupted run, both themes | `raw/snapshots/history-{light,dark}.png` (History banner with Resume Claude Code / New Run, the label in the pane header, the replayed colours), `history-ended-split-*` (Run ended banner over a live terminal of this launch), `history-interrupted-*` (warning banner: the app ended while the run was live). Looked at by the agent | PASS |
| T10 | `Scripts/test.sh cli-resume`: real Claude Code 2.1.300 and Codex 0.162.1 through `AppModel` with a SQLite database, one paid turn each | Saved, restored by a new model, history, resume, `/clear` | See "Real CLIs". Both resume; the first run's `/clear` check came too early (the reference changed later, logged), the second run passed after waiting for Claude's ready report | PASS |
| T11 | `shasum -a 256` of `~/.claude/settings.json`, `~/.codex/config.toml`, `~/.codex/hooks.json`, `~/.zshrc`, `~/.zprofile` before and after T10 | Unchanged | Identical (`raw/checksums-{before,after}.txt`) | PASS |
| T12 | `Scripts/perf-smoke.sh --phase 05` | A row compared with 13008d7 (phase 04); more than 20% analysed; a large output does not grow memory | Row de1eb16 (visible True/True, key, load 7.6): RSS 85.5 MB (+6%), descendants 32.3 MB (0%), app CPU 10.22% (+9%), switch p95 37.4 ms (+26%), 1 renderer. The phase 04 code run right after on the same Mac: RSS 101.1 MB, footprint 101.0 MB, CPU 9.98%, p95 37.0 ms: phase 05 is CPU +2%, p95 +1%, footprint +0.5% against it; the difference to the morning row is the Mac's state. 5 busy agents: 1.96% → 6.12% → 2.02% (the phase 04 code: 5.08% during; +1 point for the event log). Large output (1 000 000 lines, 80 MB): 3.71 s not recorded, 3.16 s recorded; 78.2 MB recorded, 2.8 MB on disk, 0 lost; the footprint rose at most 5.4 MB while it was recorded. See "perf-smoke and the store" | PASS (analysed) |
| T13 | `Scripts/perf-store.sh` (on de1eb16) | The launch with 1000 saved sessions measured against an empty one | 50 projects / 1000 sessions (200 tabs): restore 27–36 ms, process start → restored and window drawn 272–281 ms, RSS 111–112 MB, footprint 50–52 MB, 0 runs started, 0 renderers; empty database: 1–5 ms, 244–257 ms, RSS 85 MB, footprint 32 MB (3 launches each, Release, like Finder) | PASS |
| T14a | `Scripts/test.sh ui`, by the user with the Automation Mode approval (2026-10-16, on fe015e1, after the PR 7 review fixes) | 24 UI tests, `PersistenceUITests` included | "Executed 24 tests, with 0 failures (0 unexpected) in 394.374 seconds"; `PersistenceUITests` and `PersistenceUITestsDark` `testARestartRestoresTheTabsAndStartsNothing` passed (26.1 s each) | PASS |
| T14b | Manual checks by the user (handoff, "Running and manual checks", steps 2–4): the import of the real `projects.json`, a restart from Finder, resume of Claude and Codex | As described | NOT_RUN: needs the user | NOT_RUN |

## Phase checks (phase file "Checks")

| Check | Evidence |
|---|---|
| An empty DB, migrations, upgrade of an old schema, rollback of a failed migration | T05 |
| Restart: titles / paths / tabs / providerSessionRef are restored, the CLIs are not started on their own | T08 `aRestartRestoresTheListAndContextWithoutStartingAnything`; `PersistenceUITests` (T14a); the user's Finder check (T14b) |
| A large transcript exceeds the RAM scrollback: memory is bounded, the disk contains the expected output | T07 (60 000 lines in order on disk, 5000 in the terminal); T12 large output stage |
| Missing segment / write failure; Unicode paths and search over 1000 metadata records | T07, T08, T06 |
| The phase 03 `projects.json` (Cyrillic path, a group, a pinned project) imported once with the same IDs; a damaged file reported and kept; a second launch does not import again | T06 `ProjectListImportTests`; the real file at the user's launch (T14b) |

## Real CLIs (T10)

Command: `cd app && Scripts/test.sh cli-resume` (then the Claude test alone again). Fixture: `/private/tmp/aidesk-fixtures/phase-00/proj-a`. The launch is the app's: the Finder environment, the login shell PATH probe, the adapters' hooks; the data in `/tmp/aidesk-resume-*`.

| | Claude Code 2.1.300 | Codex CLI 0.162.1 |
|---|---|---|
| First run | `--session-id` preset; one turn "Reply with only the word PERSISTED…", finished by its Stop hook; the CLI's own exit (code 0) | the reference from its hooks (`01a14075-…`, logged as `providerSessionChanged` from none); one turn; exit 0 |
| After the restart | a new `AppModel` on the same database: the session with its reference, `runsStarted 0`; the history (12 093 / 9 330 bytes recorded) shows the reply | the same; history 23 926 bytes, shows the reply |
| Resume | `claude --resume <id>`: a new run, the earlier conversation on screen; SessionStart `source=resume` with the same ID | `codex resume --no-daemon <hooks> <id>`: a new run, the earlier conversation on screen; no SessionStart until a prompt (as in phase 04) |
| `/clear` | SessionEnd `reason=clear` (old ID), then SessionStart `source=clear` with a new ID 0.24 s later: the reference follows it, `providerSessionChanged` logged with `previous` | — |
| The log | `sessionCreated`, `runStarted`, `taskStarted`, `taskCompleted`, `runExited`, `historyOpened`, `providerResumed`, `providerSessionChanged`, `agentStateReported`; two runs, the second `resumed` = the reference | the same kinds (no `/clear`), plus `attentionSignal` (OSC 9) |

The first run of the Claude test typed `/clear` 2 s after the resumed screen appeared; the reference changed only after the 30 s wait (logged before the exit). The test now waits for Claude's ready report (SessionStart of the resume) first; the repeated run passed with the change 0.24 s after `/clear`. Logs: `raw/cli/test-cli-resume-1.log`, `raw/cli/test-cli-resume-claude-2.log`; screens `raw/cli/*.txt`.

## perf-smoke and the store (T12, T13)

### perf-smoke (P-S), row de1eb16

Command: `cd app && Scripts/perf-smoke.sh --phase 05 --record` (Release, launched like Finder, the window on the built-in Retina screen at 120 Hz, visible and key). Since this phase every one of the 30 fixture runs is recorded (`TranscriptRecorder`, in the run's own temporary data directory) and the sessions, runs and events are saved in SQLite.

| Metric | 13008d7 (phase 04, morning) | ee8a948 (phase 04 code, right after this run) | de1eb16 (phase 05) | Against 13008d7 | Against ee8a948 the same evening |
|---|---|---|---|---|---|
| RSS app + runtime, MB | 80.3 | 101.1 | 85.5 | +6% | −15% |
| Footprint, MB | 99.8 | 101.0 | 101.5 | +2% | +0.5% |
| RSS descendants, MB | 32.2 | 33.9 | 32.3 | 0% | −5% |
| CPU 60 s, % of a core | 9.38 | 9.98 | 10.22 | +9% | +2% |
| Switch p50 / p95 / max, ms | 19.1 / 29.8 / 31.4 | 26.5 / 37.0 / 41.1 | 27.0 / 37.4 / 42.7 | p95 +26% | p95 +1% |
| 5 busy agents during, % | 4.73 | 5.08 | 6.12 | +29% | +1.0 point |
| Load average | 11.92 | 7.4 | 7.56 | | |

Analysis of the regressions above 20% against 13008d7: the switch p95 (+26%) and the busy agents (+29%). The phase 04 code built from ee8a948 (`git archive`, a temporary directory) and measured right after the phase 05 run on the same Mac gives the same switch times (p95 37.0 against 37.4 ms; every switch of both runs 20–43 ms, the morning run 15–31 ms): the switches are one 120 Hz frame slower on this evening's system, not slower in this phase's code. The busy agents cost +1.0 point of a core over the phase 04 code: every hook event (10 a second here) is now logged, batched every 300 ms into one transaction. RSS moves by ±20 MB between runs of the same code (clean and reusable pages); the footprint, the memory the app really holds, is within 2%. Accepted.

Large output (the new last stage): `burst.sh 1000000` in a hidden run, 1 000 000 lines of 80 bytes as fast as the terminal reads them, once without and once with its recording.

| | Not recorded | Recorded |
|---|---|---|
| Time | 3.71 s | 3.16 s |
| App CPU time | 5.91 s | 4.67 s |
| RSS before / peak / after, MB | 128.9 / 134.0 / 132.8 | 129.3 / 208.6 / 224.2 |
| Footprint before / peak / after, MB | 92.6 / 97.3 / 97.4 | 96.5 / 101.9 / 113.0 |
| Recording | — | 78.2 MB of output, 2.8 MB on disk (LZFSE, 20 segments), 0 bytes lost, complete |

While 78 MB were recorded the footprint rose by at most 5.4 MB (not recorded: 4.7 MB): the recording does not hold the output in memory. 3 s after the end it was +16.5 MB in this run and +1.2 MB in a check run of the same code (86.3 → 91.5 → 91.6 MB not recorded, 88.6 → 90.2 → 89.8 MB recorded): memory the allocator had not returned yet after the segments were compressed (4 MiB read, compressed and checked per segment), which does not grow with the output. The RSS increase is mostly that memory kept for reuse, which the footprint does not count and the system reclaims. The terminal keeps its 5000 lines either way (`RecordingTests`). Whether it plateaus over a working day is phase 09's soak (P-E, P-F).

### The launch with 1000 sessions (P-A at this phase's scale)

Command: `cd app && Scripts/perf-store.sh`: a temporary data directory seeded once with 50 projects and 1000 sessions (one finished run and 6 events each, 200 of them tabs), then 3 launches like Finder on it and 3 on an empty one, each restoring, drawing its window and quitting.

| | 1000 sessions | Empty |
|---|---|---|
| `loadProjects` (the saved state read and the lists built) | 26.8 / 27.7 / 36.0 ms | 4.6 / 4.0 / 1.2 ms |
| Process start → restored and window drawn | 276 / 272 / 281 ms | 244 / 257 / 245 ms |
| RSS / footprint | 112 / 51 MB | 85 / 32 MB |
| Runs started, renderers | 0, 0 | 0, 0 |

1000 sessions add about 30 ms to a launch and 19 MB of footprint (the session objects of the window, no terminal); nothing is replayed until a session is shown. The popup's search over them: ≤ 24 ms per query (Debug, `PersistenceTests`).

### Found by the measurements

- **The hook messages of the agent stage were all lost** in the first run (52575a4): 30 live runs held 223 descriptors (SwiftTerm's 4 pipes and the PTY per run, and now an open segment file per run), the 5 agents passed the soft limit of 256, and `accept()` of the event socket failed with EMFILE while the hook commands timed out silently. Fixed in de1eb16: a recording opens its file only to write a buffer; the socket reports a failed `accept` with the refusals and pauses instead of spinning. The limit itself (about 40 runs) is RISKS Q33 for phase 09.
- **The measurement launch did not quit**: `NSApp.terminate` was called inside a main-actor job while `applicationShouldTerminate` now always waits for the last writes on the main actor. The measurements terminate from the run loop now; a Quit from the menu was not affected.
- **One bad row lost the rest of a batch**: the large-output stage's recorder indexed a run that had no row, and the foreign key refused it every 350 ms, dropping the other rows of the batch. Each part of a batch is now tried on its own (the first failure is still reported), and the stage records without an index.

## Problems found and fixed in the phase

- **The project opened last was not always selected after a restart** (phase 03 bug, found by the new restart test): a project write took its snapshot when queued, so a rename queued before the last opening overwrote the newer `lastOpenedAt`. Now every project write saves the project as it is when the write runs (`ProjectList.update`), checked in `ProjectListTests`.
- **A late `SessionEnd` could set the reference back to the session that ended** (after `/clear` both hooks arrive within 0.25 s, from separate hook processes): `SessionEnd` no longer sets the reference.
- **The hook socket ran out of descriptors under the perf-smoke load** (see above) and **a measurement's Quit deadlocked**: fixed in de1eb16.
- **Test interference:** the recording bursts and the replay ran on the main actor next to the runtime's main-thread measurement (`hiddenBurstDoesNotBlock…`, 0.65–1.35 s gaps when run together, 0 failures alone); `RecordingTests` now run nested in the serialized `RuntimeTests` and do their heavy checks off the main actor; the history replay yields every 64 KiB. Two tests waited on the wrong condition (a `\r\n` line split, an interrupted state set before the reconciliation) and were corrected.
- **Wording:** the recording holds what the terminal shows, the echo of typed text included; "never what you type" was replaced by the exact statement (input written to the PTY is never recorded; text typed without echo is not in it).

## Review of PR 7 (2026-10-16)

The findings of two reviews of bef3616 and their fixes are listed in the handoff ("Review of PR 7"). Commands, from `app/`:

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| R01 | `Scripts/check.sh` | Lint, core and app tests, Debug and Release builds | "swift format lint: no findings" and the layering / token rules; core: 182 tests in 32 suites passed (+5: ordered events and the end report, pages over a whole run and by bytes, an empty segment of a crash, `accept` failures); app: 160 tests in 26 suites passed, 14 opt-in skipped (+13: `PersistenceTests` "Review of PR 7" 12, `RecordingTests.aReplayInAWindowHonoursTheRecordedSizes`); "BUILD SUCCEEDED" for Debug and Release | PASS |
| R02 | The new app tests with their fixes taken out again (`xcodebuild test -only-testing:AIDeskTests/PersistenceTests/<test>`) | Each fails without its fix | Removing a project: "SQLite error 19: FOREIGN KEY constraint failed"; a deleted session's last segment: the same; Quit with the end event on its way: the recorder stayed open; a live run's size: stayed 0. The tests of the other agent's reproductions (`app/build/review-pr7/`) failed on bef3616: a stopped launch started under the new run, earliest line 6972 of 12 000, the history never loaded after the reconciliation, a 72×20 recording replayed at 80×25 in a window, the Codex reference kept, the in-between layout and tab written, the finished run over the limit kept | PASS |
| R03 | `Scripts/test.sh ui` by the user on fe015e1 | The 24 UI tests pass with the new history banner | 24 tests, 0 failures (T14a) | PASS |
| R04 | perf-smoke, `cli-resume` | — | Not run again: perf-smoke needs the Mac idle for 5.5 min (the change adds at most one main-actor event a second per recording run); `cli-resume` is paid | NOT_RUN |

## Not checked in this phase

- The manual checks with the user's data (T14b): they need the user.
- A full disk (phase 10), a damaged compressed segment in the history view (the reader reports it; no UI test), sleep / wake with recordings (phase 10), the disk growth of a real working day (phases 09 / 11).
