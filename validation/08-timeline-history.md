# Validation report 08 — task timeline, dates and provider resume

Date / commit: 2026-10-20; phase start 73ccf94 (branch `phase-08` from `main` fast-forwarded to `origin/main` 73ccf94, the merge of PR #10 with phase 07). Automated checks on 05f6b6b unless a row says otherwise (`git log 73ccf94..` lists the commits).
Environment: macOS 15.7.4 (24G517), Apple M2 Pro (12 cores), 32 GB, one screen (built-in Retina 120 Hz × 2); Xcode 26.3 (17C529), SDK 26.2, Swift 6.2.4, swift-format 6.2.3; Debug for the tests, Release for perf-smoke and perf-timeline. The Mac was busy with other work all afternoon (load 5–18).
Libraries: unchanged (SwiftTerm 1.99.0, GRDB.swift 7.11.1, the 13 pins of ADR-011); the system SQLite.
Clocks and zones: every time zone, DST, clock jump and stale event test injects its clock (`ManualTimeSource`, `TestClock`) and its `TimeZone` / `Calendar`; the Mac's clock and zone were never changed.
Data: tests use temporary databases and folders (`$TMPDIR/aidesk-timeline-*`, `notes store ✳`, `aidesk-perf-timeline.*`, `aidesk-perf-smoke-*`); the user's `~/Library/Application Support/dev.aidesk.AIDesk/` was not opened. No CLI's private files were read (`~/.claude/projects`, `~/.codex/sessions`): the timeline is built from AIDesk's own log and notes.
Raw data (outside Git): `validation/08-timeline-history/raw/snapshots/timeline-*.png`, `raw/perf-timeline/*/result.json`, `raw/perf-smoke/*.json` (phase 08) and `raw/perf-smoke/base-73ccf94/*.json` (the A/B runs of the phase 07 code).

| ID | Command / steps | Expected result | Actual result | Status |
|---|---|---|---|---|
| T01 | `cd app && Scripts/lint.sh` | No findings; layering; no raw colours | "swift format lint: no findings", the three layering lines, "design tokens: no raw or system colours …" | PASS |
| T02 | `Scripts/verify-dependencies.sh` | — | Not run: no package, pin or lock file changed | NOT_RUN (no dependency change) |
| T03 | `Scripts/test.sh core` | Core and store tests pass with warnings as errors | 278 tests in 50 suites passed (256 → 278). New: `TimelineTests` (14) — a confirmed task measured on the monotonic clock and saved with its end (3m 12s, reliability confirmed); no task and no time without a hook start (OSC 7501 working / done, a `taskStarted` from the terminal or an inferred hook); the clock set back an hour mid-task (measured 10 s; the end row "dated before the row above"; the same log without the measurement: unknown, "clock was set back"); an unmeasured length is an estimate ("about 1m 5s (from the clock)"); interrupted (Claude's OSC idle), failed (`StopFailure`), Codex's `SessionStart` with a prompt ends nothing, superseded (unknown), ended with the run (measured 6 s); a run lost with the app: unknown task and run lengths; a stale `Stop` shown with its warning and received time, ending nothing; history / resume / reattach three row kinds; a resume refused by the CLI (exit 1 after 1.2 s, no hook) is a failed resume, not with a hook, exit 0, 2 minutes or without a resume; output reports grouped, last output / last input / last task event apart; notes at their time, searched without case or diacritics (Cyrillic); the same moment in Europe/Chisinau and Asia/Tokyo ("14:03:12 GMT+3" / "20:03:12 GMT+9", the same "11:03:12 UTC"); the autumn DST hour repeated (two moments an hour apart show the same clock time with GMT+3 and GMT+2, their length 3600 s) and the spring hour skipped (120 s); durations in words. `NotesStoreTests` (4): a phase 05 database (schema v3 with a session and an event) upgraded to `v4-notes` with its data; notes round trip, edit, delete, go with their session, a note of a missing session refused; the search of titles and notes in SQLite (`aidesk_matches`) and in memory alike (Cyrillic, diacritics, words in any order, titles first, limit); 1000 notes searched in < 500 ms. `TranscriptTests.aMomentFindsTheOutputRecordedByThen`. `AgentStatusMachineTests.aClockSetBackDoesNotMakeEveryReportStale` (see "Found and fixed") | PASS |
| T04 | `Scripts/test.sh unit` | App tests pass | 217 tests in 33 suites passed (on 05f6b6b, 64.8 s). One earlier full run on 72cf171's successor failed only `RuntimeTests.hiddenBurstDoesNotBlockTheProgramOrTheMainThread` (a main-thread gap of 0.512 s against 0.5 s with the Mac at load 13; RISKS Q37) and passed when run alone (53.8 s). New: `TimelineAppTests` (7), `TimelineStyleTests` (3) — see T05, T06 | PASS |
| T05 | App `TimelineAppTests` | The phase's behaviour through `AppModel`, a SQLite store and recordings in a temporary folder, fixture runs | All passed: the task time "working · 3m 12s" from a `UserPromptSubmit` hook with the wall clock set back an hour meanwhile (`TestClock`), "task finished · took 3m 12s", the saved task measured 192 s, confirmed; Claude's `state=working` alone gives "working" with no time and "No task time…" in the tooltip, and a run ending mid-task ends the task, measured 7 s; Return through the terminal's key path is one input row (never the text; Shift+Return is not one), the ticker's output reports, the run's measured length; a row of the live run only selects (no history, the terminal kept), after the run ended the same row opens its recording at that moment (`historyFocus`, the page ends before the run's end, `historyOpened` logged `from=timeline`); notes saved, edited, deleted, found by `searchTitlesAndNotes` and restored after a restart; a resume of a conversation that does not exist (`exit-with.sh 1`) is "The resume did not start: Claude Code exited with code 1…" and the timeline's "Resume failed · exit code 1", a resume with a hook is not, a Codex session without a reference and a session whose folder is gone say why (the folder not recreated); a full-screen program keeps its alternate screen byte for byte through hook events, OSC 7501, a Return report, a note, the timeline shown, searched and a live row selected | PASS |
| T06 | `TimelineStyleTests`, `DesignTokensTests` | The new table equals the code; contrast | The 12 rows of "Timeline" in `DESIGN-SYSTEM.md` equal `TimelineEntry.Category.symbol` / `.color`; every symbol colour ≥ 3:1 on `islandBackground` in both themes. No colour token added | PASS |
| T07 | `Scripts/test.sh snapshots` (`timeline`) | Pictures, both themes | Passed (7 tests); `timeline-{light,dark}.png`: the Timeline tab with the day heading "Tuesday, 20 October 2026 · GMT+3", rows with symbols, details, "hook · confirmed" / "AIDesk · confirmed", the summary (last output / input / task event), the selected row's details with the time and UTC; the pane header and the status bar "working · 3s". `timeline-history-{light,dark}.png`: a stopped shell's input row opened the recording, banner "History · read-only output of this run … showing the output up to … the selected event", Earlier / Later Output, Back to Terminal, New Run | PASS |
| T08 | `xcodebuild build-for-testing` | The UI test target builds | "TEST BUILD SUCCEEDED" with `TimelineUITests` / `TimelineUITestsDark` and the updated `AttentionUITests` | PASS |
| T09 | `Scripts/perf-smoke.sh --phase 08`, interleaved A/B with 73ccf94 | A row against 47c65c5; more than 20% analysed | See "perf-smoke" | PASS (analysed) |
| T10 | `Scripts/perf-timeline.sh` (5000 and 20 000 events) | Opening, scrolling, searching a long timeline; the task time's cost | See "perf-timeline" | PASS |
| T11 | `Scripts/test.sh cli-resume` (real Claude Code and Codex, one short paid turn each) | Resume after a restart (phase 05) plus the timeline and a refused resume | Not run yet: waits for the user's go (paid) | NOT_RUN |
| T12 | `Scripts/test.sh ui` with the user's Automation Mode approval | 34 UI tests, `TimelineUITests` and `TimelineUITestsDark` included | Not run yet: needs the user's approval | NOT_RUN |
| T13 | The user's checks (handoff, "Running and manual checks") | As described | Not done yet | NOT_RUN |

## Phase checks (phase file "Checks")

| Check | Evidence |
|---|---|
| UTC display, timezone change, DST, clock jump, interval reliability | T03 `theSameMomentInTwoZones`, `theHourRepeatedAtTheEndOfDSTIsToldApart`, `aClockSetBackDoesNotChangeTheMeasuredLength`, `anUnmeasuredLengthIsAnEstimate`, `aClockSetBackDoesNotMakeEveryReportStale`; T05 the task time with the clock set back |
| An alternate-screen CLI stays visually correct after timeline events | T05 `timelineEventsNeverWriteIntoTheTerminal` |
| Resume per provider in a fixture directory; an unavailable resume gives a clear error | T05 `aRefusedResumeAndAnUnavailableOneSayWhy` (fixtures); real CLIs T11 |

## Found and fixed

- **A clock set back made every agent report stale** (phase 04's `AgentStatusMachine`). Reports were ordered by their own time; after the Mac's clock went back an hour, every later hook was an hour "older" than the last one and was ignored for an hour: a task would stay "working" forever. Found by the first run of `theTaskTimeCountsFromAConfirmedStartOnTheMonotonicClock`. Now a report that arrives at an earlier wall time than the last one did (by more than 2 s) starts the order again; a genuinely late report is still stale (core test, red before the fix).
- **The timeline list was slow with thousands of rows**: perf-timeline's first run took ~540 ms to open 5000 events, with a 490 ms main-thread stall and 26% CPU while 20 events a second arrived. The list now shows the newest 200 rows with "Earlier rows (N more)" (search covers all of them); see "perf-timeline".
- **Output reports redrew the session's views each minute**: perf-smoke against the phase 07 code showed 2–3 of 20 switches a frame slower. A report wrote `session.lastOutputAt`, a stored field of the whole `session` value (the tab reads it) and its row; it no longer does (05f6b6b), the log keeps the report and the run's end the exact last output.

## perf-smoke

Rows in `validation/perf-smoke.md`. The previous row is 47c65c5 (phase 07, clean A/B: RSS 78.7 MB, descendants 32.1 MB, CPU 8.47%, switch p95 30.9 ms). The Mac was busy (PhpStorm and other work, load 5–18), so the phase 07 code at 73ccf94 (current `main`) was built separately in a scratchpad worktree and run in between (13:05–13:45). Switch samples, 20 each, p50 / p95 / max (ms), app CPU (%):

| Run | Code | p50 | p95 | max | CPU | Note |
|---|---|---|---|---|---|---|
| 13:06 | phase 08 e224d67 | 18.6 | 24.7 | 28.5 | 7.40 | before the fix |
| 13:12 | 73ccf94 | 18.2 | 19.7 | 34.2 | 7.23 | |
| 13:17 | phase 08 e224d67 | 18.3 | 27.1 | 39.4 | 7.21 | before the fix |
| 13:22 | 73ccf94 | 18.1 | 19.7 | 31.0 | 7.16 | |
| 13:29 | phase 08 (05f6b6b's code) | 17.9 | 20.1 | 26.5 | 7.33 | window not key in the second half: not recorded |
| 13:34 | 73ccf94 | 37.7 | 48.1 | 50.3 | 0.84 | window not visible: invalid |
| 13:39 | phase 08 (05f6b6b's code) | 19.5 | 22.0 | 35.6 | 7.05 | recorded |

Analysis. RSS, descendants and CPU of both codes are the same within the spread (CPU 7.05–7.40% against 7.16–7.23%; 5 busy agents 3.9–4.8% during against 4.6–4.7%). Before the fix the median switch was the same but 2–3 of 20 switches took one more frame (24–28 ms against one outlier of the phase 07 code); the cause was the minute's output report rewriting `session.lastOutputAt` (above). After the fix p95 is 20.1 and 22.0 ms against 19.7 ms (+2…+12%). Against the previous row 47c65c5: RSS +4%, descendants 0%, CPU −17%, switch p95 −29%. No regression above 20%. The Timeline tab is not shown in perf-smoke (the side panel shows Files); its cost is perf-timeline's.

## perf-timeline

`Scripts/perf-timeline.sh [events]` (new): the Release app like Finder, a data directory of its own; a Claude session with N events logged through the app's own log (runs, prompts, permissions, tools, ends, output reports, inputs, attention) and 50 notes; window 1280 × 760 on the built-in screen.

| Measure | 5000 events, 500-row list (12:53) | 5000 events, 200-row list (12:56) | 20 000 events, 200 rows (13:51) | 20 000, built off the main thread (13:57) |
|---|---|---|---|---|
| Open the tab (log read + rows + drawn), 5 times | 211 / 184 / 182 / 180 / 180 ms | 185 / 160 / 162 / 161 / 159 ms | 400 / 360 / 368 / 363 / 371 ms | 375 / 350 / 358 / 357 / 362 ms |
| Longest main-thread stall while opening | 149 ms | 117 ms | 221 ms | 94 ms |
| Build of the rows (`SessionTimeline.build`) | 11.4 ms | | 51 ms | 48 ms (another thread) |
| Search, 10 queries (filter + draw) | 16–31 ms, stall ≤ 114 ms | 17–30 ms, stall ≤ 95 ms | 63–124 ms, stall ≤ 152 ms | 63–124 ms, stall ≤ 150 ms |
| Scroll every row, steps of 0.9 screen | 5051 rows, 313 steps: median 8.5 ms, p95 20.2, max 30 ms; stall ≤ 27 ms | | 20 051 rows, 1265 steps: median 7.8, p95 18.4, max 48 ms; stall ≤ 45 ms | |
| List every row ("Earlier rows" until none) | 130 ms | | 4.0 s (100 clicks' worth at once) | |
| 200 events at 20 a second while shown | app CPU 15.7%, stall ≤ 98 ms | 11.7%, stall ≤ 65 ms | 16.8%, stall ≤ 101 ms | 18.2%, stall ≤ 52 ms |
| Memory (footprint): before / open / after | 38.8 / 59.2 / 85.1 MB | | 39.3 / 75.8 / 87.7 MB | |

The first run (12:49, every row listed) took 535–565 ms to open with a 490 ms stall and 26.5% CPU for the arriving events: hence the row window. Since 13:57 the rows are built on another thread (`rebuildOffMain`); what stays on the main thread when the tab opens is the store's pages arriving and the 200 rows drawn. Twenty events a second is ten times a busy agent's rate (perf-smoke's busy agent sends two); real arrivals are applied at most every 0.5 s.

The task time (same runs): five Claude-like fixture sessions with a task open each (their `UserPromptSubmit` hooks), app CPU over 30 s: one of them shown with the side panel on Files 0.72–0.86%, with its Timeline tab shown 0.94–1.30%, a shell without a task shown 0.00–0.03%. The four hidden agents' tasks have no view and so no timer; the cost is that of one visible session's header and status bar redrawn once a second (once a minute after an hour, since e224d67).

## Real CLIs

Not run yet (T11): `Scripts/test.sh cli-resume` sends one short paid request per provider (as in phase 05); the refused resume of a random conversation ID sends none. Waits for the user's go.

## Self-review of the phase diff

`git diff 73ccf94..HEAD`: no secrets, no debug output, no CLI private file read, no write into a PTY besides the user's own keys (the Return observer never consumes a key); the global CLI configuration untouched (no CLI was run yet). The `addResolvedSession(resuming:)` parameter is for tests and measurements only. Known limit: the timeline keeps the newest 50 000 events of a session (it reads the whole log in pages of 5000 to get them; a line under the list says so).
