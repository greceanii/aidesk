# Phase 09 — scale, resources and optimization: report

Branch `phase-09` from `main` = `origin/main` 7de2839. Target Mac: Apple M2 Pro (12 cores), 32 GB, macOS 15.7.4 (24G517); Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; SwiftTerm 1.99.0 (2dad6a1), GRDB 7.11.1. The Mac was busy with the user's own work during the measurements (PhpStorm, a VM; load averages are recorded with each run). Raw results stay in `app/build/perf-scale/`, `app/build/perf-smoke/` and `validation/09-performance/raw/` (not in Git).

## Checks

| ID | Check | Result | Evidence |
|---|---|---|---|
| T01 | RISKS Q37 / Q40 / Q41: timing tests in the full unit run | PASS — 5 of 5 full runs in a row (225 tests) | below |

## 09.1 — the perf-smoke log, phases 02–08

Rows of `validation/perf-smoke.md` (all on the built-in Retina screen at 120 Hz, the same profile: 30 PTYs, 5 printing, 1 visible ticker):

| Phase | Commit | RSS, MB | Footprint, MB | CPU, % of a core | Switch p50 / p95, ms | Load | Note |
|---|---|---|---|---|---|---|---|
| 02 | 70859b4 | 71.5 | 90.1 | 8.53 | 20.8 / 24.5 | 5.5 | baseline |
| 03 | 6333859 | 81.6 | 108 | 10.17 | 33.9 / 47.8 | 8.4 | the shell UI; one more frame per switch accepted (Q28) |
| 14 | e76511e | 82.5 | 99.7 | 9.64 | 21.7 / 34.2 | 10.8 | Islands layout |
| 04 | 13008d7 | 80.3 | 99.8 | 9.38 | 19.1 / 29.8 | 11.9 | agents, attention |
| 05 | de1eb16 | 85.5 | 101.5 | 10.22 | 27.0 / 37.4 | 7.6 | the phase 04 code gave the same that evening |
| 06 | b8f5a42 | 81.7 | 99.6 | 8.21 | 16.2 / 21.6 | 8.1 | the side panel's default tab became the file tree |
| 07 | fea4e67 | 45.4 | 100.3 | 9.76 | 25.2 / 30.9 | 14.7 | RSS low from memory compression |
| 07 | 47c65c5 | 78.7 | 100.8 | 8.47 | 20.6 / 30.9 | 6.8 | clean A/B |
| 08 | 05f6b6b | 82 | 101.2 | 7.05 | 19.5 / 22.0 | 6.9 | output reports no longer redraw the session |

Trends and what they say:

- **Memory is flat since phase 03.** The footprint stayed at 99.6–101.5 MB from phase 14 to 08 while agents, persistence, recordings, files, Git and the timeline were added; RSS 78.7–85.5 MB except fea4e67, where memory compression on a loaded Mac took RSS to 45 MB with the footprint unchanged. RSS is therefore not a reliable regression metric on a busy Mac; the footprint is (09.10).
- **CPU is the visible streaming terminal.** 7–10% of a core with a ticker shown, against about 1% with a waiting one (phase 02): SwiftTerm draws on the CPU, on a Retina screen at 120 Hz (RISKS Q27). The phase rows move within ±20% of each other, and the moves were explained by the Mac's load or by the UI around the terminal (phase 06: −20%; phase 08: −17%).
- **The switch is one to four 120 Hz frames.** p95 21.6–47.8 ms, far below the 150 ms target. One frame is 8.3 ms, so ±20% of a 22 ms p95 is less than a frame: the phase 05, 07 and 08 analyses needed interleaved A/B runs to tell code from load. The 20% threshold on the switch measures the Mac more than the code (09.10).
- **The descendants are constant** (30 fixture processes, 32 MB), as they should be: they are the fixtures, not the app.
- **Hidden output costs time, not memory.** A million lines in a hidden run: 3.6–4.1 s on a quiet Mac (8–9.6 s at load 14.7); recorded, the peak footprint rose by up to 60–100 MB while it printed and came back; never a byte lost.
- **Accepted deviations carried into this phase:** Q27 (the visible streaming terminal), Q28 (one more frame per switch since 03), Q33 (descriptors: open for 60 PTYs), Q36 (syntax tree memory), and the 05 / 07 rows explained by the Mac's state.

## 09.Q — timing tests in the full unit run (RISKS Q37, Q40, Q41)

Command: `cd app && Scripts/test.sh unit`, five times in a row; the logs of failed runs in `validation/09-performance/raw/unit/`.

| Series | Code | Load (1 min) | Result |
|---|---|---|---|
| Before | 7de2839 | 7.7–18.8 | 2 of 5 passed. `hiddenBurstDoesNotBlockTheProgramOrTheMainThread` failed 3 times (main-thread gap 0.81, 1.14, 1.07 s against 0.5 s), `aWatcherStormListsTheShownFolderOnceInAWhile` once (5 listings, 3 reports), `aRefusedResumeAndAnUnavailableOneSayWhy` once. The burst test passed 4 iterations of its suite run with the timeline and files suites only: the gap is the other suites' main-thread work |
| Relaxed, first runtime fix | working tree | 24–31 | 3 of 5 passed: `aRefusedResume…` once, `aHiddenDocumentIsNotParsedByALateEditOrAReload` once (fixed 0.8 s pause) |
| Relaxed, first runtime fix | working tree | 7–15 | 3 of 5 passed: `aRefusedResume…` twice — `.exited code 1, length nil, events []`: the second cause of Q41 |
| After both Q41 fixes | working tree (committed with this step) | 8.8–14.8 | **5 of 5 passed** (225 tests each, 59–61 s) |

Decision (RISKS Q37, Q40): **relax to what the user sees**, not isolate. A number of the test host's main thread is not asserted any more (the host's main thread is shared with every suite beside the test); the Release app's own stalls are measured by `Scripts/perf-scale.sh` where nothing else runs on its main thread. Upper bounds that say "never one per event" stay; lower bounds are the one result the user waits for; fixed pauses before a check became `eventually`. Isolation (a second, serialized test launch) was rejected: the Mac's own load stays (phase 07 saw failures without the new suites), it costs another test launch, and it keeps the machine's state inside functional tests.

Found on the way (RISKS Q41, a real defect, not a timing test): a run that ended right after its start on a busy Mac was shown ended without its start or end facts, so a refused resume was not told as one. Two causes, two fixes, two regression tests (`RuntimeTests.aProgramThatExitsAtOnceStillStarted`, red → green with the process facts read late; `TimelineAppTests.aLateStartEventDoesNotShowTheEndBeforeItsFacts`).

## 09.2 — dataset and fixture profiles

- **Metadata:** `--seed-store 50x20` (`StoreSeed`, phase 05): 50 projects, 1000 sessions (4 tabs per project = 200 tabs, every third of the rest archived), one finished run and six events each, Claude sessions with a provider reference; written into the run's own data directory, never the user's.
- **Fixture projects:** small folders under the data directory (a README and a PHP file; the workday adds a 1 MB PHP file and a Git repository made by the script with a Git home of its own).
- **Fixture programs** (`app/Fixtures`): `silent.sh` (waits, like an agent waiting for the user), `ticker.sh <interval>` (an 81-byte line per interval), `burst.sh <n>` (n lines as fast as the terminal reads), `agent-load.sh` (title spinner 10/s, a hook event every 0.5 s through the real `aidesk-hook`), `exit-with.sh`, and new `workday-agent.sh <provider> <seed> [work] [idle]` (a task of ~90 s: UserPromptSubmit hook, a spinner line redrawn 10/s with colours and erase-line, 20 lines of pseudo-random hex every 2 s, PostToolUse every 5 s, a file written every 10 s, a Stop hook; then ~4 minutes silent; ~1.5 KB/s while working).
- **Profiles** (`Scripts/perf-scale.sh`, `AIDesk/Diagnostics/PerfScale*.swift`, `PerfWorkday.swift`):

| Profile | Command | Load |
|---|---|---|
| P-A | `perf-scale.sh a` | 50 projects / 1000 saved sessions, 0 processes: 60 s idle, the Cmd+K popup typed key by key (6 queries, 33 keys, each until the popup filtered for it and was drawn), the store search of titles and notes (10 queries), 20 switches to saved sessions in projects far apart |
| P-B | `perf-scale.sh b` | the same metadata + 30 fixture PTYs in three projects (25 `silent.sh`, 5 `ticker.sh 0.1`), started 5 at a time (the per-run cost), 60 s warm-up, 60 s with the output hidden (a waiting session shown) and 60 s with a ticker shown, 20 near switches (first ↔ last tab of a project) and 20 far switches (across projects), the popup over 1030 sessions with the output running |
| P-C | (end of `b`) | the split with two streaming tickers shown: 60 s CPU, 20 pane focus changes, 20 tab switches in the main pane |
| P-D | `perf-scale.sh d` | 60 fixture PTYs in three projects: 9 tickers at 0.1 s (810 B/s), 2 at 0.01 s (8.1 KB/s), 3 busy agents with hooks, 46 waiting; all recorded; 120 s sample; then a hidden `burst.sh 1000000` beside them |
| P-E | `perf-scale.sh e` | 100 cycles: a session printing 10 lines/s is created, shown, waited for, stopped (graceful) and deleted; a sample every 10 cycles; the objects of deleted cycles followed by weak references |
| P-F | `perf-soak.sh` | the workday (`PerfWorkday`): 50 × 20 saved sessions, four fixture projects, three `workday-agent.sh` agents with hooks, a server log (`ticker.sh 2`), six waiting sessions, all recorded; on schedules: a switch every 2 min, the popup every 10, the Timeline tab every 15, the 1 MB PHP file shown highlighted for 2 min every 20 (Q36), the Changes tab of the Git project every 30, an agent stopped / archived / replaced every 30 (archived beyond six deleted), a short-lived shell every 15; a sample every 60 s inside the app and outside it |

## 09.3 — method

- **Build and launch:** Release (`Scripts/build.sh Release`), started like Finder (`env -i` with launchd's variables, `open -n -W`), `--data-root` in the temporary directory (perf-scale) or `validation/09-performance/raw/soak-*/data` (soak). Window 1280 × 760 points on the primary screen (the built-in Retina display, 120 Hz, scale 2), the same placement as perf-smoke.
- **Scrollback** 5000 lines per terminal (`RunTerminal.scrollbackLines`); **renderers** = terminal views in a window (`renderingTerminalCount`).
- **Memory:** `task_info` resident size and physical footprint of the app process (which holds the runtime; there is no helper); descendants = every process whose session is a live run's leader (`ProcessInspector`), their RSS summed. RSS and footprint are not compared with each other.
- **CPU:** the app's user + system time over the stage divided by its length (100% = one core); descendants likewise.
- **Wakeups and disk:** `proc_pid_rusage` (package idle + interrupt wakeups, bytes written) over the stage.
- **Main thread:** a timer on the main run loop every 10 ms during a 20 s window after each CPU stage (it adds ~100 wakeups/s, so it is not running while CPU and wakeups are measured), and during the P-D burst; worst lateness, p99, ticks later than 16.7 ms and 100 ms. The soak runs it every 100 ms (~10 wakeups/s of its own).
- **Latency:** a switch from the selection change until the terminal is in the window and the window drew it (perf-smoke's definition); a switch to a saved session or a pane focus change until the next turn of the run loop and the drawn window; a popup key from the insert into the field editor until the popup filtered for that query (a probe the popup sets only during the measurement, `PerfProbe`) and its window drew. Nearest-rank p50 / p95; counts are stated.
- **Process tree:** the app, the fixture programs (zsh, Python), `aidesk-hook` for hook events; no CLI, no helper.
- **Repetitions:** short measurements were repeated (below); the Mac was busy with the user's work (load 9–31), and in some runs the window was covered (`visible [False, False]`): those runs say nothing about drawing.
