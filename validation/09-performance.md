# Phase 09 — scale, resources and optimization: report

Branch `phase-09` from `main` = `origin/main` 7de2839. Target Mac: Apple M2 Pro (12 cores), 32 GB, macOS 15.7.4 (24G517); Xcode 26.3 (17C529), Swift 6.2.4, SDK 26.2, swift-format 6.2.3; SwiftTerm 1.99.0 (2dad6a1), GRDB 7.11.1. The Mac was busy with the user's own work during the measurements (PhpStorm, a VM; load averages are recorded with each run). Raw results stay in `app/build/perf-scale/`, `app/build/perf-smoke/` and `validation/09-performance/raw/` (not in Git).

## Result

DONE (2026-10-21). On the target Mac with 50 projects, 1000 saved sessions and 30 / 60 live fixture runs the app meets the budgets now in `PERFORMANCE.md`: start 282–303 ms, idle 0.04% of a core, far tab switch p95 48–82 ms (was 201–457 ms before the session index), popup key p95 32–51 ms, 60 hidden runs drain at full pace, 300 create / close cycles leave nothing. Soaks of 8, 4 and 3 hours: descriptors, threads, processes and the database flat; finished sessions no longer keep their terminals; the footprint reaches a plateau of ~155 MB after 2½–3 hours (a terminal's scrollback filling up and the allocator keeping freed memory — not a leak, accepted by the user, RISKS Q42). Against PhpStorm on the user's real sessions: the IDE itself 5.0 GB / 217% CPU, AIDesk 75 MB / 0.17%; the CLI side is the same programs in both. Five fixes (09.6), perf-smoke without regression, UI tests 34 / 34 and the Finder check by the user, closing `check.sh` green. Not covered: the rotation of recordings by the total limit in a soak (phase 05 tests cover it), a cold start with purged caches.

## Checks

| ID | Check | Result | Evidence |
|---|---|---|---|
| T01 | RISKS Q37 / Q40 / Q41: timing tests in the full unit run | PASS — 5 of 5 full runs in a row (225 tests) | below |
| T02 | P-A: 50 projects / 1000 saved sessions | PASS (budgets met with the window visible) | 09.4 |
| T03 | P-B / P-C: + 30 PTYs, split | PASS after 09.6 (far switch p95 201–457 → 65–82 ms) | 09.4, 09.6 |
| T04 | P-D: 60 PTYs, drain, burst | PASS | 09.7 |
| T05 | P-E: 100 / 300 cycles | PASS | 09.8 |
| T06 | Start with 1000 sessions (`perf-store.sh`) | PASS (282–303 ms) | 09.4 |
| T07 | Profiles (Time Profiler) | DONE | 09.5 |
| T08 | Soak: script and 15-minute runs | PASS (2 runs) | 09.9 |
| T09 | Soak: 8 hours | DONE — flat descriptors / threads / processes / database, 0 refused hooks; footprint grew 4 h to a plateau: cause found and fixed (09.6 fix 4); the rotation by the limit not exercised | 09.9 |
| T15 | Soak re-run on 1a2c8b5: 4 hours | DONE — the fix holds (the runtime keeps 10 runs, not 11 → 16), descriptors / threads / processes / database flat; the footprint still grows for 2½–3 h (+9.6 MB/h, night +13.6) to a lower plateau (~155 MB, −2.2 MB/h in the last hour) while resident memory falls; the cause of the rest not identified (RISKS Q42); the rotation still not exercised | 09.9 |
| T16 | Soak with heap snapshots: 3 hours (RISKS Q42) | DONE — the app's live objects grow +3.3 MB/h after the first half hour, mostly the server log's terminal filling its 5000-line scrollback (bounded); the rest of the footprint growth is freed memory the allocator keeps (malloc dirty +27 MB against +6.4 MB allocated); no class of the app's own objects grows with the sessions; the footprint drift of the first hours accepted by the user | 09.9 |
| T10 | perf-smoke rows (v1 A/B with 05f6b6b / 7de2839, first v2 row) | PASS — rows 1a2c8b5 v1 and v2 recorded; no regression attributable to phase 09 | 09.10 |
| T11 | PhpStorm comparison | DONE — with the user's windows: PhpStorm itself 5.0 GB RSS / 217% CPU (not idle) against AIDesk 75 MB RSS (73 MB footprint) / 0.17%; a CLI session costs the same in both (the same binaries) | 09.11 |
| T12 | UI tests | PASS — run by the user with the Automation Mode approval, 2026-10-21, on 564b3ee (app code of 1a2c8b5): 34 tests, 0 failures, 645 s | `validation/09-performance/raw/ui/test-ui-1.log` (local) |
| T13 | Release from Finder with the user's data | PASS — confirmed by the user 2026-10-21 ("ok"): switching projects and tabs, Cmd+K search, the status bar's "N sessions running" | handoff step 5 |
| T14 | Closing checks (`Scripts/check.sh`) | PASS — 2026-10-21 (ended 21:10), load 10–14: lint clean, core 285 / 285, unit 228 / 228 (no crash), Debug and Release built. Before it: the run of 10-20 at load 59–60 was not valid (timing failures); the run of 10-21 20:57 (load 6–10) crashed the unit test process in `FileWatcher.deliver` (a use after free, phase 06 code) — fixed (09.6, 5th fix) — and failed two tests (`aProjectInsideALargerRepositoryFollowsTheWholeRepository`, `theSessionInFocusIsNotNotified`) that passed 3 of 3 alone and in the run after the fix | `validation/09-performance/raw/check-1.log`, `check-2.log`, `check-3.log` (local) |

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

## 09.4 — start, popup, switches, idle, base memory, cost per session

Results in `app/build/perf-scale/` and `app/build/perf-store/` (local). "Covered" = the window was behind the user's own windows during the run (`visible [False, False]`): no drawing, the latencies then mostly measure the loaded Mac; those runs are listed but not used for the budgets.

**Start with 1000 saved sessions** (`Scripts/perf-store.sh`, three launches each, after a fresh build; not a cold start with purged file caches, which needs `sudo purge`):

| Data | Restore | Process start → window drawn | Footprint | Runs started / renderers |
|---|---|---|---|---|
| 50 projects, 1000 sessions | 34–43 ms | 282–303 ms | 45–47 MB | 0 / 0 |
| empty | 1–5 ms | 262–292 ms | 31 MB | 0 / 0 |

**P-A — 1000 saved sessions, no process** (`perf-scale.sh a`, four runs, load 11–14):

| Run | Window | Idle CPU 60 s | Wakeups | Footprint | Popup open | Popup key p50 / p95 (33 keys) | Store search p50 / p95 | Switch to a saved session p50 / p95 (20) |
|---|---|---|---|---|---|---|---|---|
| 18:59 | covered | 0.02% | 0.1/s | 71.5 MB | — | 42.7 / 234.8 ms | 4.2 / 22.1 ms | 121.8 / 143.2 ms |
| 19:02 | covered | 0.47% | 0.3/s | 70.9 MB | — | 17.0 / 46.5 ms | 3.9 / 22.4 ms | 57.4 / 74.2 ms |
| 19:14 | visible | 0.04% | 0.2/s | 53.6 MB | — | 17.3 / 32.0 ms | 4.1 / 10.1 ms | 36.3 / 49.3 ms |
| 19:59 | visible | 0.04% | 0.1/s | 62.4 MB | 79.2 ms | 16.0 / 44.2 ms | 5.1 / 15.2 ms | 33.9 / 50.3 ms |

Idle: 19 descriptors, 4 threads, no renderer, no run started, no disk writes; the 50 projects are not watched or listed while closed (A14 at scale).

**P-B — 1000 saved + 30 fixture PTYs** (`perf-scale.sh b`, the clean run 20:20 at load 6.6 with the window visible; earlier runs below in 09.6):

- **Cost of a hidden waiting run** (the ramp 5 → 25 runs): footprint +0.47 MB, 6 descriptors and 2 threads per run in the app; the descendant (`zsh` running `silent.sh`) about 1 MB RSS each. The first five runs with the first renderer: +23 MB.
- **CPU:** hidden output (5 tickers hidden, a waiting session shown) app 1.50%, descendants 0.45%, 2.2 wakeups/s; visible output (a ticker shown) app 9.03%, 124 wakeups/s — the visible streaming terminal of RISKS Q27, as in perf-smoke (7.05–8.47%).
- **Switches:** near (first ↔ last tab of a 10-tab project) p50 36.9 / p95 45.5 / max 72.1 ms; far (across projects) p50 71.7 / p95 82.1 / max 82.5 ms.
- **Popup over 1030 sessions with the tickers running:** opening 100.6 ms; a key p50 19.0 / p95 50.5 ms.
- **Memory:** footprint 83.6 MB with the output hidden, 109.8 MB with one streaming terminal shown, 172.1 MB with two (P-C): a visible terminal's drawing (layers, glyph caches) costs 25–60 MB on the Retina screen; hidden terminals cost what the ramp shows.
- **Main thread:** worst lateness 2.0 ms (hidden output), 17.4 ms (visible), no tick later than 100 ms.

**P-C — the split with two streaming terminals shown:** app CPU 15.91% (two visible streams), descendants 0.54%, 2 renderers; pane focus p50 16.7 / p95 23.7 ms; a tab switch in the main pane p50 32.3 / p95 38.4 ms; main thread worst 8.6 ms.

## 09.7 — 60 PTYs, hidden runs keep draining (P-D)

`perf-scale.sh d` after the Q33 fix (20:56, load 15.5, window visible): all 60 started (0 failures); 386 descriptors (soft limit 10240), 128 threads, footprint 127.4 MB (37.6 MB before), descendants 63 processes / 74.9 MB; over 120 s app CPU 6.51%, descendants 3.58%, 5.5 wakeups/s, app disk writes 201 KB/s (recordings grew 27 KB/s, the rest is the database and the segments' index), 768 hook messages, 0 refused; main thread worst 13.7 ms, p99 1.0 ms.

**Draining:** the newest line of each hidden ticker against the lines its interval allows since the start: 0.971–0.972 for the 0.1 s tickers and 0.844 for the 0.01 s ones — exactly what the same fixture reaches with its output going to `/dev/null` outside the app (0.970 and 0.843 over 20 s): the gap is zsh's own time per line, not the terminal. Hidden runs are never stopped or frozen; they read at full pace.

**Backpressure:** a hidden `burst.sh 1000000` beside the 60: 4.39 s, main thread worst 11.5 ms, footprint peak 135.7 MB and back; the other tickers kept their pace during it (same ratios after). Recordings of the 60 runs plus the burst: 7.6 MB on disk.

The run before the Q33 fix (19:04, load 28.5) also passed — the limit had been raised to 2560 by a framework by then — with 386 descriptors at a soft limit read as 256 at launch; that dependency on what ran first is what the fix removed.

## 09.5 — profiles

Time Profiler (`xcrun xctrace record --template 'Time Profiler' --attach <pid>`) on the Release app during the perf-scale runs; summaries by `app/Scripts/trace-summary.py` (traces in `validation/09-performance/raw/traces/`, local).

| Trace | Window | Main thread | What took it |
|---|---|---|---|
| `popup.trace`, P-A popup and switches, 45 s, before 09.6 | visible | 2.0 s sampled | SwiftUI graph updates; of the app's own code: `SessionListPopup.body` 357 ms, of it the filter over 1000 sessions 383 ms incl. `SessionSearch.matches` (six localized searches per session per word) 237 ms and `SessionItem.access` (Observation registering every field read of every session) 142 ms |
| `switch.trace`, P-B switches and popup, 40 s, before 09.6 | covered | 11.6 s sampled | `TabStrip.body` 683 ms → `AppModel.tabs(of:)` 614 ms: every tab row, scroll arrow and menu asked for a project's tabs by filtering all 1030 sessions; `AppModel.session(_:)` (a linear search) 112 ms; `SessionListPopup.body` 624 ms; terminal drawing 204 ms |
| `switch2.trace`, the same after 09.6, 15 s | covered | 4.3 s sampled | the app's own frames are small: terminal drawing 111 ms, `TabStrip.body` 26–41 ms, the rest is SwiftUI and AppKit |
| `wide.trace`, P-D 60 runs, 60 s | visible | 3.2 s sampled (5.3% of a core) | SwiftUI updates of the tab buttons and sidebar rows (title spinners of the three agents: `TabButton.body` 95 ms, `ProjectRow.body` 40 ms), titles 40 ms, hooks (`AgentHub.receive` → `AppModel.receiveHook`) 34 ms for ~400 messages. Off the main thread (2.5 s): SwiftTerm's I/O worker parsing the 60 PTYs (1.2 s), the recordings' flush (215 ms), the database batches (126 ms) |

Findings by the areas the phase names:

- **MainActor:** the switch and the popup were dominated by O(all sessions) work in view bodies (fixed in 09.6). Hooks and titles are cheap (≈0.1 ms a message). No long main-thread stall in any stage after the fix (worst 17 ms in P-B, 14 ms in P-D, 11.5 ms during the burst).
- **SwiftUI invalidation:** reading every session's fields in a body made SwiftUI and Observation track 1000 objects per view (the `Hasher` / `AnyKeyPath.hash` / `__RawDictionaryStorage.find` self time of `popup.trace`). After 09.6 a view reads only its project's sessions; the popup still reads all of them (it searches all of them) — accepted, within its target.
- **Terminal render surfaces:** renderers = visible panes (1, 2 with the split, 0 in P-A with 1000 sessions); a hidden terminal draws nothing. A visible streaming terminal costs 8–9% of a core on the Retina screen (Q27) and 25–60 MB of drawing memory.
- **Watcher / Git churn:** nothing for closed projects (P-A idle: 0.1 wakeups/s, no disk writes with 50 projects); Git follows only the shown workspace (phase 07 `perf-git.sh`; the workday shows the Changes tab of its repository every 30 minutes).
- **I/O queues:** the PTYs are read and parsed off the main thread by the engine; recordings flush on their own queue (27 KB/s for 60 runs); the database is written in batches through the one writer.
- **AttentionCenter event flow:** 768 hook messages in 120 s from three busy agents beside 57 other runs, 0 refused, ~34 ms of main thread a minute.

## 09.6 — fixes of the measured bottlenecks

1. **Sessions indexed by project and ID** (`AppModel.sessionIndex`, `SessionIndex`; 87ff86d). `tabs(of:)`, `sessions(of:)`, `session(_:)` and `liveSessionCount(of:)` read the index; they still read `sessions` so views follow changes of the list, but a view now reads only its project's sessions. The status bar's "N sessions running" is a view of its own, so a switch does not count all sessions again.
2. **The popup searches one text per session** (`SessionSearchFields.text`): the fields joined one a line, one localized search per word instead of six (a query word has no whitespace, so it never matches across fields; `aWordNeverMatchesAcrossTwoFields`).
3. **Open-file limit raised at launch** (`FileLimit`, Q33).
4. **A finished session off the tab row releases its terminal** (`AppModel.releaseTerminalIfUnshown`; 1a2c8b5): when a session whose run ended is archived or its tab closed, or its run ends while it has no tab, the terminal (grid and scrollback) is discarded once the run's recording is complete; the session then shows its history from the recording, as a session restored after a restart does. A run not recorded in full keeps its terminal (the only copy of its output). Found by the night soak; `perf-scale.sh e --cycle-end archive`, 40 archived sessions with a full scrollback each: footprint 36 → 290 MB before, 35 → 65–82 MB after (`PersistenceTests.aFinishedSessionOffTheTabRowReleasesItsTerminal`, red → green).
5. **The file watcher's stream no longer reaches a freed watcher** (`FileWatcher.Target`; found by the closing `check.sh`, phase 06 code): the FSEvents stream held the watcher unretained, so a callback already running on the stream's queue when the watcher was released (every test model; in the app at quit) used freed memory — the unit test process crashed in `deliver`. The stream now retains a small target that holds the watcher weakly; a late callback finds nothing. `FileWatcherLifetimeTests.aWatcherReleasedWhileItsEventsArriveDoesNotCrash` (200 watchers released while files are written): heap-use-after-free under Address Sanitizer before, 3 of 3 clean after.

Effect (perf-scale b; the A/B with the harness commit c107b89 built separately, both covered by the user's windows, load 6.4–9.1; and the clean run after the fix):

| Build | Window | Near switch p50 / p95 | Far switch p50 / p95 | Popup key p50 / p95 | Split tab switch p50 / p95 |
|---|---|---|---|---|---|
| before (c107b89), 4 runs, load 7–15 | covered | 72.2–77.6 / 96.1–265.8 ms | 138.1–180.6 / 200.9–457.2 ms | 45.3–54.7 / 117.2–158.5 ms | 61.6–102.4 / 78.5–205.3 ms |
| after (87ff86d…e52e7af), 4 runs, load 7–16 | covered | 37.3–49.2 / 55.7–62.1 ms | 103.3–132.8 / 119.8–180.8 ms | 41.3–48.1 / 94.2–155 ms | 36.3–49 / 64.6–87.1 ms |
| after, 2 runs, load 6.3–6.6 | **visible** | 32.1–36.9 / 41.5–45.5 ms | **51.5–71.7 / 65.1–82.1 ms** | 18.0–19.0 / 41.9–50.5 ms | 32.3–42.3 / 38.4–182.8 ms |

Repeated after the fixes: the unit tests (226, all passed), the core tests of search and the file limit, perf-scale a / b / d / e, the short soak; perf-smoke — see 09.10.

## 09.8 — 100 create / run / close cycles (P-E)

`perf-scale.sh e` twice with 100 cycles and once with 300 (each cycle: a session printing 10 lines/s, shown, waited for, stopped gracefully, deleted):

| Run | Descriptors (start → every sample) | Threads | Runtime entries after delete | Objects of deleted cycles alive | Footprint, MB (every 10 cycles) | Settled |
|---|---|---|---|---|---|---|
| 100 cycles, 19:09 | 23 → 26, flat | 7 | 0 / 0 | ≤ 1 (the latest), 0 settled | 36 → 69…87 (no trend) | 50.9 MB, 0 recording folders |
| 100 cycles, 21:00 | 23 → 26, flat | 7–8 | 0 / 0 | ≤ 1, 0 settled | 38 → 53…90 | 67.5 MB, 0 folders |
| **300 cycles, 21:08** | 23 → 26, flat | 7–9 | 0 / 0 | ≤ 1, 0 settled | 37 → 71 at 10, then 69–77 from cycle 80 to 300 | 71.3 MB, 0 folders |

No steady growth of retained objects, descriptors, threads or runtime entries; zombies 0; every deleted session's recordings removed. The footprint jumps at the first cycles (the first renderer, fonts, the allocator's pools) and then stays on a plateau with ±8 MB of allocator noise (A22).

## 09.9 — soak: the script and the short runs

`Scripts/perf-soak.sh` (P-F) and `Scripts/perf-soak-analyze.py`. Two 15-minute runs with the recordings' limit at 1 MB (`validation/09-performance/raw/soak-short-*`):

- run 1 found two problems of the script, fixed: the samples waited for actions of up to three minutes (gaps of 182 s), and the default 64 MB limit would never rotate in a night (the workday records 3–4 MB an hour; now 8 MB);
- run 2: 17 samples exactly 60 s apart, every action done (7 switches, 2 popups, timeline, editor, Changes, an agent replaced, a short shell), 10 live runs throughout, 180 hook messages, 0 refused, 0 zombies inside the app, 28 descriptors after the stop; app CPU mean 2.0% (p95 7.1%), descendants 0.2%, wakeups 28/s (10/s of them the soak's own heartbeat), disk writes 17 KB/s; the 1 MB PHP file: footprint 110 → 180 MB while shown highlighted, 120 MB after it was closed (Q36); 15 minutes cannot tell the warm-up from a drift: the night run does.

### The night run (8 hours)

`Scripts/perf-soak.sh --duration 8h` started by the user, 2026-10-20 21:33 → 2026-10-21 05:34, on e52e7af…b6524fe (the code before the terminal release below); folder `validation/09-performance/raw/soak-20261020-213200` (local). The Mac stayed busy with the user's VM, PhpStorm and Chrome all night (load 12–38).

- **Ran as planned:** 8.00 h, 482 samples 60–61 s apart, every action on schedule (240 switches, 48 popups, 32 timelines, 24 editor cycles with the 1 MB PHP file, 16 Changes tabs, 16 agents replaced, 32 short-lived shells), 10–11 live runs throughout, 5210 hook messages and 0 refused, 0 zombies inside the app (at most 4 short-lived `aidesk-hook` children of the agents' shells seen from outside, reaped), every run stopped at the end, 21 descriptors after the stop.
- **Flat (drift after the 15-minute warm-up):** descriptors +0.04/h (81–95), threads +0.03/h (24–30), descendants 10, their RSS +0.06 MB/h, `lsof` rows −0.2/h, the database 3.1 → 6.0 MB (+0.16 MB/h), the data folder +1.1 MB/h.
- **CPU and wakeups:** app median 2.25% of a core (mean 2.71, p95 7.3, max 11.5), descendants 0.25%; wakeups median 15/s (10/s of them the soak's own 100 ms heartbeat); disk writes 23.5 KB/s.
- **Recordings:** at most 9.3 MB on disk with the limit at 8 MB; the index held 6.2 MB at the end (closed segments compressed; the open segments of the live runs are on disk uncompressed and never removed while recording). The total limit never had to remove anything: the workday deletes archived sessions beyond six, and their recordings go with them. **The rotation by the limit was therefore not exercised by the soak** (it is covered by the phase 05 recording tests).
- **Footprint — a finding:** it grew for the first four hours (hourly medians 127, 137, 155, 169, 179 MB; +13.6 MB/h from 0:15 to 4:00) and then held (179, 170, 173, 166 MB; −2.1 MB/h from 4:00 to 8:00); overall +5.9 MB/h. Four hours is when the workday reaches its steady state of six archived agent sessions. `perf-scale.sh e --cycle-end archive` confirmed a cause (the re-run below shows it was only part of the growth): **every finished session kept its terminal (the grid and up to 5000 lines) until it was deleted** — 40 archived sessions took the footprint from 36 to 290 MB, ~6.3 MB each. In real use the archive is not capped, so the memory grew with the number of sessions finished in a launch. Fixed (09.6, 4th fix): the same 40 cycles now hold 65–82 MB.
- **Main thread:** median of the per-minute worst lateness 30.5 ms; 204 ticks later than 100 ms in 8 hours, 97 of them in the minutes of a popup opening (the popup over 1016 sessions, its opening measured 79–101 ms on a quiet Mac), the worst 750 ms at load ~38.
- **RISKS Q36:** 24 cycles of the 1 MB PHP file shown highlighted for 2 minutes: +26…+70 MB while shown (mean +52 MB), back to within −20…+11 MB of the level before once closed (mean +3.7 MB); no step left behind across the night.


### The re-run on the fixed code (4 hours)

`Scripts/perf-soak.sh --duration 4h` started by the user, 2026-10-21 07:23 → 11:24, on 1a2c8b5 (the terminal release; later commits are documents only); folder `validation/09-performance/raw/soak-20261021-072339` (local). The user's VM, PhpStorm and Chrome stayed open (load ~10 at the end).

- **Ran as planned:** 4.00 h, 242 samples exactly 60 s apart, every action on schedule (120 switches, 24 popups, 16 timelines, 12 editor cycles, 8 Changes tabs, 8 agents replaced, 16 short-lived shells), 10–11 live runs, 2656 hook messages and 0 refused, at most 1 zombie inside the app (4 short-lived hook children from outside), every run stopped at the end, 21 descriptors after the stop.
- **The fix holds in the workday:** the runtime keeps 10 runs throughout — the live ones; in the night run it kept 11 → 16 as archived sessions kept their terminals.
- **Flat:** descriptors +0.04/h (81–90), threads +0.10/h (24–29), descendants 10–11 and their RSS −0.23 MB/h, `lsof` rows +0.08/h, the database 3.0 → 7.9 MB (+0.30 MB/h), the data folder +1.8 MB/h.
- **CPU and wakeups:** app mean 2.14% of a core (p95 5.3, max 8.3; by `ps` 2.12%), descendants 0.19%; wakeups mean 21/s (10/s the soak's heartbeat); disk writes 22.8 KB/s.
- **Recordings:** at most 8.3 MB on disk with the limit at 8 MB; the index, which counts the closed segments only (the open segments of live runs are never removed), held 4.6 MB at the end, so nothing was removed. **The rotation by the limit is still not exercised by a soak** (phase 05 recording tests cover it).
- **Footprint — lower, but still growing for 2½–3 hours:** half-hour medians 113, 124, 128, 138, 145, 151, 156, 157 MB (night run at the same times: 114, 132, 134, 140, 154, 159, 157, 176, 180); +9.6 MB/h from 0:15 to 4:00 (night +13.6), +4.4 MB/h from 2:30, −2.2 MB/h from 3:00; max 199 MB (an editor cycle). Resident memory fell meanwhile, 106 → 72 MB (night 100–112 MB): the growth is memory the app no longer touches and the system compressed, not working memory. The plateau comes when the workday reaches its six archived agent sessions, as in the night run, but an archived session costs ~1 MB after the fix (40 archived: 35 → 65–82 MB, 09.6), so six of them do not explain ~45 MB. **The cause of the remaining growth is not identified** (RISKS Q42); candidates: the heap left fragmented by the peaks (the 1 MB editor file +50…+64 MB every 20 minutes, the popup over 1016 sessions) or state of the long agent sessions kept until they are deleted. `perf-soak.sh --heap-every <s>` now takes `heap` / `footprint` snapshots of the app (classes and sizes only) and the analysis compares the first with the last.
- **Main thread:** median of the per-minute worst lateness 40 ms; 92 ticks later than 100 ms in 4 hours (night: 204 in 8), the worst 370 ms.
- **RISKS Q36:** 12 editor cycles: +50…+64 MB while shown (mean +54), back to +2…+16 MB of the level before once closed (mean +5.2).

### The heap snapshots (3 hours, RISKS Q42)

`Scripts/perf-soak.sh --duration 3h --heap-every 1800` started by the user, 2026-10-21 11:33 → 14:34, on 1a2c8b5; folder `validation/09-performance/raw/soak-20261021-113336` (local; `heap/` holds six `heap -s` and six `footprint` snapshots, classes and sizes only).

- **The run** repeats the 4-hour one: 182 samples 60 s apart, every action on schedule (90 switches, 18 popups, 12 timelines, 9 editor cycles, 6 Changes tabs, 6 agents replaced, 12 short-lived shells), 10 live runs, 1993 hook messages and 0 refused, 0 zombies inside the app, 21 descriptors after the stop; descriptors, threads, descendants and the database flat; app CPU 2.3%. Footprint half-hour medians 115, 126, 130, 147, 153, 157, 149 MB — the same curve. A snapshot (a corpse fork) holds the main thread up to ~0.3 s: 116 ticks later than 100 ms in 3 hours, several of them in the minutes of a snapshot.
- **Live objects** (`heap`, every allocation that is still referenced): 48.3 MB at the start, 70.7 MB at 30 minutes (the terminals filling their screens and scrollback), then 71.4, 75.1, 76.1, 77.4 MB at 151 minutes — **+6.7 MB in two hours (+3.3 MB/h)**. Of it, +2.6 MB are terminal lines: SwiftTerm's `BufferLine` / `CellStoragePage` grow by ~900 every 30 minutes, one line every 2 seconds — the workday's server log (`ticker.sh 2`) filling its 5000-line scrollback (~880 bytes a line, ~4.4 MB full), which it reaches at ~2.8 hours, when the footprint stops growing. The agents' terminals fill theirs within minutes and are released when they are archived. Nothing of the app's own grows with the sessions: 1010 → 1015 `SessionItem`, 9 event arrays (215 KB), 1320 small string dictionaries (0.5 MB).
- **Freed memory the allocator keeps:** the malloc zones' dirty memory (`footprint`: tiny, nano, small, medium, large) grew 95 → 122 MB from 30 to 151 minutes against +6.4 MB allocated — about **+20 MB of freed memory kept in the zones**, left by the peaks: the 1 MB PHP file adds ~55 MB while shown every 20 minutes and its level after closing rose 115.6, 121.8, 128.1 … 150.5 MB over the run. The system takes such pages back under memory pressure (in the 4-hour run resident memory fell 106 → 72 MB while the footprint grew).
- **Conclusion (RISKS Q42):** not a leak. The footprint growth of the first 2½–3 hours is a bounded scrollback filling up (by design, 5000 lines a terminal) plus the allocator keeping freed memory after the peaks; both stop (the plateau of every run). The soak budget's footprint drift (≤ 5 MB/h) is not met for the first hours, while the live objects grow +3.3 MB/h until the scrollback is full; **the deviation was accepted by the user on 2026-10-21.** A possible mitigation, not measured: give freed memory back after a large document closes (`malloc_zone_pressure_relief`).

## 09.11 — AIDesk against PhpStorm (read-only)

`Scripts/process-tree-cost.py` reads the process table only (`ps`); nothing is attached to PhpStorm, nothing in it is changed. Raw: `validation/09-performance/raw/phpstorm/` (local; names and sizes only, no paths).

**PhpStorm, 2026-10-21 15:11–15:18, the user's real working set.** The protocol asked for two projects with one Claude Code and one Codex session each; PhpStorm's terminal held 20 sessions instead — 17 with Claude Code, 2 with Codex and 1 idle shell (16 / 3 / 1 five minutes later). The user chose to keep this measurement as their real working set (2026-10-21) and to compare the CLI side per session, since the CLI binaries are the same in both apps. Load 11–16.

| Side (120 s) | Processes | RSS | CPU, % of a core |
|---|---|---|---|
| PhpStorm itself (its bundle: the JVM, JCEF `cef_server` helpers, fsnotifier) | 10 | 5007 MB | 216.7 |
| Command-line side: Claude Code | 18 | 1937 MB | 20.7 |
| — MCP servers (`npm exec … mcp`, `chrome-devtools-mcp`) | 86 | 1303 MB | 7.3 |
| — other `node` (incl. the IDE's Tailwind language server with 63 `oxide-helper` processes, 489 MB) | 75 | 770 MB | 7.5 |
| — Codex | 2 | 64 MB | 0.05 |
| — shells, other | 40 | 373 MB | 1.4 |
| Command-line side, total | 221 | 4445 MB | 37.0 |

Per terminal session (60 s, a second pass): a Claude Code session with its MCP servers median 186 MB RSS (51–850 MB; a few long-running ones hold most), median 1.0% CPU, 5 processes; a Codex session median 16 MB, 0.02%. PhpStorm's own CPU was not idle (216% over the two minutes, the main process 40% at the end): indexing or inspections were running; its RSS of the main process alone was 2.9–4.3 GB between passes. The Tailwind language server is started by the IDE, not by a CLI, and counts as the IDE's cost although `process-tree-cost.py` files it under `node`.

**AIDesk, 2026-10-21 15:22–15:27, the Release build started from Finder by the user**, two of the user's projects, one Claude Code and one Codex session in each (fresh, idle at their prompt). Load 12–25 (PhpStorm with its 20 sessions still open).

| Side (120 s) | Processes | RSS | CPU, % of a core |
|---|---|---|---|
| AIDesk itself (one process: the UI and the PTY runtime; no helper) | 1 | 74.8 MB (footprint 73 MB) | 0.17 |
| Command-line side: Claude Code | 2 | 268 MB | 2.25 |
| — MCP servers | 16 | 701 MB | 0.66 |
| — Codex | 2 | 199 MB | 0.47 |
| — `node`, other | 6 | 102 MB | 0.04 |
| Command-line side, total | 26 | 1270 MB | 3.42 |

Per session (60 s): Claude Code 240 and 363 MB, 4 processes (3 MCP), 0.8–0.9% CPU; Codex 370 and 372 MB, 9 processes (5 MCP), 0.15–0.42%. AIDesk starts the CLI as the session's leader (no shell in between for an agent session).

**What the numbers say:**

- **The app side** is where the two differ: PhpStorm itself held 5.0 GB resident and used 217% of a core over two minutes (indexing or inspections were running, so this is not its idle cost), its main process alone 2.9–4.3 GB; AIDesk held 75 MB and used 0.17%. The IDE's Tailwind language server (489 MB, 64 processes) adds to PhpStorm's side. PhpStorm hosted 20 sessions and AIDesk 4; AIDesk's measured cost per further live session is ~0.5 MB of its footprint, 6 descriptors and 2 threads (P-B, 09.4), so 20 sessions would add ~10 MB to it.
- **The command-line side** is the same programs in both apps and costs what the CLI and its MCP servers cost: 200–370 MB for a fresh Claude Code or Codex session with this user's MCP configuration. The per-session medians in PhpStorm (Claude Code 186 MB, Codex 16 MB) are lower because those sessions had been idle for hours and the system had compressed their memory (resident size does not count compressed pages), not because of the host. Moving sessions from PhpStorm to AIDesk does not change this side.
- **The saving** therefore comes from not keeping the IDE open for the agents: here ~4.9 GB of resident memory and the IDE's background CPU, if PhpStorm is closed — not from the CLIs. With PhpStorm open for coding anyway, AIDesk adds ~75 MB and ~0.2% of a core on top.

**What PhpStorm has and AIDesk does not** (AIDesk's scope, phases 06–07 "Out of scope"): code intelligence (indexing, PHP completion, navigation, refactoring, inspections, LSP and language servers such as Tailwind); a debugger (Xdebug) and run configurations; editing beyond a highlighted editor of up to 1 Mi characters without semantic analysis or folding; Git beyond status, diff and worktrees (no stage / commit / push / merge, no conflict resolution); database tools, an HTTP client, a test runner UI, Docker and deployment tools, local history and plugins. AIDesk is a place for agent sessions next to the IDE, not a replacement for it.

## 09.10 — perf-smoke rows, the revised threshold and profile

Run 2026-10-21 05:50–06:35 while the user was away (the user's VM, PhpStorm and Chrome kept running: load 6–29), each run under `caffeinate -d -i` so the display stayed on. Only runs with the window visible at the start and the end of the sample count.

| Run | Profile | Window | CPU | Switch p50 / p95 | Footprint | 5 busy agents (during) | Large output not recorded / recorded |
|---|---|---|---|---|---|---|---|
| phase 09 1a2c8b5 #1 | v1 | visible | 10.28% | 25.1 / 28.9 ms | 99.6 MB | 5.57% | 3.68 / 3.45 s |
| phase 08 7de2839 #1 | v1 | covered at the end | — | — | — | — | — |
| phase 09 #2 (recorded) | v1 | visible | 8.51% | 21.2 / 34.2 ms | 101.9 MB | 5.00% | 3.67 / 3.42 s |
| phase 08 #2 | v1 | visible | 9.99% | 25.1 / 30.0 ms | 100.8 MB | 11.26% | 4.53 / 5.84 s |
| phase 09 (recorded) | v2 | visible | 10.45% | 57.3 / 80.2 ms | 124.5 MB | 7.90% | 5.65 / — s |
| phase 09, profiler attached 15 s | v2 | visible | 9.16% | 21.5 / 30.2 ms | 124.6 MB | — | — |
| phase 09 | v2 | covered | (invalid) | | | | |

Against the phase 08 code run beside it: CPU −15…+3%, switch p95 −4…+14% (+4 ms), footprint ±1% — within the threshold; busy agents half the CPU (the session index: every hook and title change re-renders the tab row and sidebar, which no longer read all sessions), the hidden large output 25–40% faster. Against the phase 08 row 05f6b6b (CPU 7.05%, p95 22.0 ms) the CPU is +21% and p95 +55%, which the phase 08 code reproduces today (9.99%, 30.0 ms): the Mac's state. The v2 series starts at 1a2c8b5 (two valid runs: p95 30–80 ms, footprint 124.5 MB = v1 + 23 MB of metadata for 1000 sessions).

`perf-scale.sh b` repeated after the terminal release (06:20, visible, load 6–8): visible output 8.68%, near switch p50 / p95 19.7 / 32.1 ms, far 43.2 / 48.2 ms, popup opening 89.1 ms, key 16.7 / 36.1 ms, split tab switch 20.4 / 26.0 ms, main thread worst 7.6 ms — the best run of the phase.

Threshold and profile, revised (`PERFORMANCE.md`, "perf-smoke"): the footprint instead of RSS, the switch p95 judged with at least two frames (17 ms), a row valid only with the window visible, A/B when the Mac is busy; profile v2 with 1000 saved sessions.
